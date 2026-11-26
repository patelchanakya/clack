"""Crop every final part symmetrically about its centre, keeping the key-origin contract:
an image's centre is always the part's origin. Run after composite.py:
  python3 crop.py <final>
Caps (key_sq_*), cap shadows and the rail are left whole: the keyboard stretches them through the centre column."""
import sys, glob, os
import numpy as np
from PIL import Image

d = sys.argv[1]
for f in sorted(glob.glob(f"{d}/mk_*.png")):
    if "capshadow" in f or "rail" in f:
        continue   # same canvas as the caps: stretched through the centre column like them
    im = Image.open(f)
    a = np.asarray(im)[..., 3]
    h, w = a.shape
    ys, xs = np.nonzero(a > 2)
    if len(xs) == 0:
        continue
    cx, cy = w / 2, h / 2
    hw = int(np.ceil(max(cx - xs.min(), xs.max() + 1 - cx))) + 2
    hh = int(np.ceil(max(cy - ys.min(), ys.max() + 1 - cy))) + 2
    hw, hh = min(hw, w // 2), min(hh, h // 2)
    box = (int(cx - hw), int(cy - hh), int(cx + hw), int(cy + hh))
    im.crop(box).save(f, optimize=True)
    print(os.path.basename(f), im.size, "->", (box[2] - box[0], box[3] - box[1]))
