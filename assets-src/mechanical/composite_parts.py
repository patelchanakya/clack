"""Combine render_keys.py passes into final RGBA parts. Run:
  python3 composite_parts.py <raw> <final> && python3 crop.py <final>

  <name>_lit + _bare + _obj   object over its soft contact shadow (as ../composite.py)
  <name>_lit + _bare          shadow only: black with alpha (the cap's shadow layer)
  <name>_obj                  object only
  <name>_glint                light-only image -> alpha = brightness (screen-like "over")
"""
import sys, glob, os
import numpy as np
from PIL import Image

d, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)


def load(p, mode):
    return np.asarray(Image.open(p).convert(mode), dtype=np.float32)


def save(img, name):
    Image.fromarray((img * 255 + 0.5).clip(0, 255).astype(np.uint8)).save(f"{out}/{name}.png", optimize=True)
    print("ok", name)


def shadow(base, gain=2.2, cap=0.62):
    L = load(base + "_lit.png", "RGB").mean(2)
    B = load(base + "_bare.png", "RGB").mean(2)
    sh = np.clip(1 - L / np.maximum(B, 1), 0, 1)
    return np.clip(sh * gain, 0, cap) ** 0.9


names = {os.path.basename(p).rsplit("_", 1)[0] for p in glob.glob(f"{d}/*.png")}
for base_name in sorted(names):
    base = f"{d}/{base_name}"
    has = {k: os.path.exists(f"{base}_{k}.png") for k in ("lit", "bare", "obj", "glint")}
    if has["lit"] and has["obj"]:
        sh = shadow(base)
        O = load(base + "_obj.png", "RGBA") / 255
        a = O[..., 3:4]
        alpha = a + sh[..., None] * (1 - a)
        rgb = np.where(alpha > 0, O[..., :3] * a / np.maximum(alpha, 1e-6), 0)
        save(np.concatenate([rgb, alpha], 2), base_name)
    elif has["lit"]:
        sh = shadow(base, gain=2.0, cap=0.55)
        save(np.concatenate([np.zeros(sh.shape + (3,)), sh[..., None]], 2), base_name)
    elif has["obj"]:
        save(load(base + "_obj.png", "RGBA") / 255, base_name)
    if has["glint"]:
        rgb = load(base + "_glint.png", "RGB") / 255
        a = rgb.max(2, keepdims=True)
        col = np.where(a > 1e-4, rgb / np.maximum(a, 1e-4), 0)
        save(np.concatenate([col, a], 2), base_name + "_glint")
