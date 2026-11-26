"""Arcade passes -> app PNGs at 64 px/unit (renders are 128 px/unit).
Usage: python3 composite.py <renderdir> <outdir>

  *_lit/_bare/_obj  -> subject over a soft contact shadow (same maths as ../composite.py)
  *_glint, *_led    -> light-only images: alpha = brightness, so plain "over" acts as screen
  ar_switch_*_obj   -> straight copy (window sprite, no ground)
"""
import sys, glob, os
import numpy as np
from PIL import Image

d, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)


def save(arr, name):
    img = Image.fromarray((arr * 255 + 0.5).clip(0, 255).astype(np.uint8), "RGBA")
    img = img.resize((img.width // 2, img.height // 2), Image.LANCZOS)
    img.save(f"{out}/{name}.png", optimize=True)
    print("ok", name, img.size)


def load(p, mode):
    return np.asarray(Image.open(p).convert(mode), dtype=np.float32) / 255


for lit in sorted(glob.glob(f"{d}/*_lit.png")):
    base = lit[:-8]
    L = load(lit, "RGB").mean(2)
    B = load(base + "_bare.png", "RGB").mean(2)
    O = load(base + "_obj.png", "RGBA")
    sh = np.clip(1 - L / np.maximum(B, 1e-3), 0, 1)
    sh = np.clip(sh * 2.2, 0, 0.62) ** 0.9
    a = O[..., 3:4]
    alpha = a + sh[..., None] * (1 - a)
    rgb = np.where(alpha > 0, O[..., :3] * a / np.maximum(alpha, 1e-6), 0)
    save(np.concatenate([rgb, alpha], 2), os.path.basename(base))

for g in sorted(glob.glob(f"{d}/*_glint.png") + glob.glob(f"{d}/*_led.png")):
    rgb = load(g, "RGB")
    a = rgb.max(2, keepdims=True)
    col = np.where(a > 1e-4, rgb / np.maximum(a, 1e-4), 0)
    name = os.path.basename(g)[:-4]
    if name.endswith("_led"):
        name = name[:-4]
    save(np.concatenate([col, a], 2), name)

for s in sorted(glob.glob(f"{d}/ar_switch_*_obj.png")):
    save(load(s, "RGBA"), os.path.basename(s)[:-8])
