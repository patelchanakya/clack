"""Arcade control-panel deck: printed laminate artwork and the plexi overlay above it.
Usage: python3 build_deck.py <outdir>   (writes ar_deck.jpg and ar_plexi.png)

Original artwork, no references: an indigo field, neon speed stripes sweeping up to the
right, a halftone fade, a vanishing-point grid low on the panel and scattered four-point
sparkles. The plexi is a separate transparent layer: cleaning-swirl hairlines that only
light up inside the window reflection band (as real scratches do), the band itself, and
edge haze. Both are 880 x 480 (2x of a 440 x 240 pt keyboard) and are aspect-filled by the app.
"""
import sys, os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

out = sys.argv[1] if len(sys.argv) > 1 else "/tmp"
os.makedirs(out, exist_ok=True)
W, H = 880, 480
SS = 3                                  # supersample for anti-aliasing
rng = np.random.default_rng(1985)


def hexc(h, a=255):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + (a,)


# ---------------------------------------------------------------- laminate
w, h = W * SS, H * SS
yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
# indigo field, a touch lighter at the top-left where the light falls
base = np.array(hexc("#1a1242")[:3], np.float32)
top = np.array(hexc("#2b1d63")[:3], np.float32)
t = np.clip((xx / w * 0.4 + (1 - yy / h) * 0.6), 0, 1)[..., None]
img = base * (1 - t) + top * t

# halftone dots fading in toward the top right
cell = 14 * SS
cx = (xx // cell + 0.5) * cell
cy = (yy // cell + 0.5) * cell
fade = np.clip((xx / w - 0.45) * 1.8, 0, 1) * np.clip(1.15 - yy / h * 1.6, 0, 1)
r = fade * cell * 0.42
dot = ((xx - cx) ** 2 + (yy - cy) ** 2) < r ** 2
img[dot] = img[dot] * 0.35 + np.array(hexc("#7a3cff")[:3]) * 0.65

lam = Image.fromarray(img.clip(0, 255).astype(np.uint8), "RGB").convert("RGBA")
dr = ImageDraw.Draw(lam, "RGBA")

# vanishing-point grid low on the panel (horizon at 62 % height)
hz = h * 0.62
vp = (w * 0.5, hz)
grid = hexc("#ff3fa4", 42)
for i in range(-16, 17):
    x0 = w * 0.5 + i * w * 0.09
    dr.line([vp, (x0, h)], fill=grid, width=2 * SS)
for k in range(1, 9):
    yk = hz + (h - hz) * (k / 8) ** 1.9
    dr.line([(0, yk), (w, yk)], fill=grid, width=2 * SS)

# neon speed stripes sweeping up to the right across the lower half
def stripe(y0, thick, col, slope=-0.32, glow=True):
    pts = [(-50, y0), (w + 50, y0 + slope * (w + 100)),
           (w + 50, y0 + slope * (w + 100) + thick), (-50, y0 + thick)]
    if glow:
        g = Image.new("RGBA", lam.size, (0, 0, 0, 0))
        ImageDraw.Draw(g).polygon(pts, fill=col[:3] + (120,))
        g = g.filter(ImageFilter.GaussianBlur(10 * SS))
        lam.alpha_composite(g)
    dr.polygon(pts, fill=col)

stripe(h * 0.80, 18 * SS, hexc("#ff2e88"))
stripe(h * 0.80 + 26 * SS, 9 * SS, hexc("#ffd21a"))
stripe(h * 0.80 + 42 * SS, 5 * SS, hexc("#18e0ff"))
stripe(h * 0.36, 4 * SS, hexc("#18e0ff", 200), slope=-0.32)
stripe(h * 0.36 + 9 * SS, 2 * SS, hexc("#ff2e88", 200), slope=-0.32, glow=False)

# zig-zag bolt band, top left
zz = []
for i in range(14):
    zz.append((i * 34 * SS, h * 0.12 + (0 if i % 2 else 16 * SS)))
dr.line(zz, fill=hexc("#ffd21a", 150), width=4 * SS, joint="curve")

# four-point sparkles
for _ in range(36):
    x, y = rng.uniform(0, w), rng.uniform(0, h * 0.7)
    s = rng.uniform(4, 12) * SS
    a = int(rng.uniform(90, 220))
    col = hexc(rng.choice(["#ffffff", "#9ff3ff", "#ffd0f0"]), a)
    dr.polygon([(x, y - s), (x + s * 0.18, y - s * 0.18), (x + s, y), (x + s * 0.18, y + s * 0.18),
                (x, y + s), (x - s * 0.18, y + s * 0.18), (x - s, y), (x - s * 0.18, y - s * 0.18)], fill=col)

lam = lam.resize((W, H), Image.LANCZOS).convert("RGB")
# print texture: slight paper grain and a few pale scuffs in the ink
a = np.asarray(lam, np.float32)
a += rng.normal(0, 3.2, a.shape[:2])[..., None]
a *= 0.96
Image.fromarray(a.clip(0, 255).astype(np.uint8)).save(f"{out}/ar_deck.jpg", quality=88, optimize=True)
print("ok ar_deck.jpg")

# ---------------------------------------------------------------- plexi
pl = Image.new("RGBA", (w, h), (0, 0, 0, 0))
# window reflection band: broad, soft, diagonal from top-left
yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
d = (xx / w * 0.75 - yy / h * 0.55 + 0.05)
band = np.exp(-((d - 0.18) / 0.09) ** 2) * 0.10 + np.exp(-((d - 0.36) / 0.025) ** 2) * 0.05
# edge haze: the plexi's polished edge lifts the last few points
ex = np.minimum(xx, w - xx) / (w * 0.04)
ey = np.minimum(yy, h - yy) / (h * 0.06)
haze = np.clip(1 - np.minimum(ex, ey), 0, 1) ** 2 * 0.10
alpha = band + haze
refl = np.zeros((h, w, 4), np.float32)
refl[..., :3] = 255
refl[..., 3] = alpha * 255
pl = Image.fromarray(refl.clip(0, 255).astype(np.uint8), "RGBA")

# hairlines: cleaning swirls (arcs) and straight scuffs; bright inside the band, faint outside
scr = Image.new("L", (w, h), 0)
sd = ImageDraw.Draw(scr)
for _ in range(240):
    cx, cy = rng.uniform(-0.2, 1.2) * w, rng.uniform(-0.2, 1.2) * h
    R = rng.uniform(0.15, 0.8) * w
    a0 = rng.uniform(0, 360)
    span = rng.uniform(4, 22)
    sd.arc([cx - R, cy - R, cx + R, cy + R], a0, a0 + span, fill=int(rng.uniform(90, 255)), width=1 * SS)
for _ in range(70):
    x, y = rng.uniform(0, w), rng.uniform(0, h)
    L = rng.uniform(10, 90) * SS
    ang = rng.uniform(0, math.pi)
    sd.line([(x, y), (x + L * math.cos(ang), y + L * math.sin(ang))], fill=int(rng.uniform(80, 220)), width=1 * SS)
s = np.asarray(scr, np.float32) / 255
lightup = 0.10 + np.clip(band / 0.10, 0, 1) * 0.65
sa = s * lightup
comb = np.asarray(pl, np.float32) / 255
ao = comb[..., 3] + sa * (1 - comb[..., 3])
comb[..., 3] = ao
comb[..., :3] = 1
pl = Image.fromarray((comb * 255).clip(0, 255).astype(np.uint8), "RGBA").resize((W, H), Image.LANCZOS)
pl.save(f"{out}/ar_plexi.png", optimize=True)
print("ok ar_plexi.png")
