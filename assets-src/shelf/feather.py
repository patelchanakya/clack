"""Fade a rendered asset's alpha to zero near its borders, so a contact shadow that reaches
the frame edge never shows a hard rectangle. Usage: python3 feather.py <png>... (in place)"""
import sys
import numpy as np
from PIL import Image

for path in sys.argv[1:]:
    im = np.asarray(Image.open(path).convert("RGBA"), dtype=np.float32)
    h, w = im.shape[:2]
    fx = np.clip(np.minimum(np.arange(w), w - 1 - np.arange(w)) / (w * 0.14), 0, 1)
    fy = np.clip(np.minimum(np.arange(h), h - 1 - np.arange(h)) / (h * 0.14), 0, 1)
    m = np.outer(fy, fx)
    m = m * m * (3 - 2 * m)                     # smoothstep
    im[..., 3] *= m
    Image.fromarray(im.clip(0, 255).astype(np.uint8)).save(path, optimize=True)
    print("feathered", path)
