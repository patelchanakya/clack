"""Combine lit/bare/obj passes into final RGBA assets with soft contact shadow."""
import sys, glob, os
import numpy as np
from PIL import Image
d, out = sys.argv[1], sys.argv[2]
# optional shadow strength and ceiling (defaults are the Typewriter/Mechanical look)
GAIN = float(sys.argv[3]) if len(sys.argv) > 3 else 2.2
CAP = float(sys.argv[4]) if len(sys.argv) > 4 else 0.62
os.makedirs(out, exist_ok=True)
for lit in sorted(glob.glob(f"{d}/*_lit.png")):
    base = lit[:-8]
    L = np.asarray(Image.open(lit).convert("RGB"), dtype=np.float32).mean(2)
    B = np.asarray(Image.open(base + "_bare.png").convert("RGB"), dtype=np.float32).mean(2)
    O = np.asarray(Image.open(base + "_obj.png").convert("RGBA"), dtype=np.float32) / 255
    sh = np.clip(1 - L / np.maximum(B, 1), 0, 1)
    sh = np.clip(sh * GAIN, 0, CAP) ** 0.9
    a = O[..., 3:4]
    rgb = O[..., :3] * a  # premultiplied subject over black shadow
    alpha = a + sh[..., None] * (1 - a)
    rgb_out = np.where(alpha > 0, rgb / np.maximum(alpha, 1e-6), 0)
    img = np.concatenate([rgb_out, alpha], 2)
    Image.fromarray((img * 255 + 0.5).clip(0, 255).astype(np.uint8)).save(f"{out}/{os.path.basename(base)}.png", optimize=True)
    print("ok", os.path.basename(base))


for g in glob.glob(f"{d}/*_glint.png"):
    # light-only image -> RGBA whose alpha is its brightness, so plain "over"
    # compositing behaves like a screen blend
    rgb = np.asarray(Image.open(g).convert("RGB"), dtype=np.float32) / 255
    a = rgb.max(2, keepdims=True)
    col = np.where(a > 1e-4, rgb / np.maximum(a, 1e-4), 0)
    img = np.concatenate([col, a], 2)
    Image.fromarray((img * 255 + 0.5).clip(0, 255).astype(np.uint8)).save(f"{out}/{os.path.basename(g)}", optimize=True)
    print("ok", os.path.basename(g))
