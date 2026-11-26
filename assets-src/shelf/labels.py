"""Box label and stamp textures for the Shelf boxes. Run with plain python3 (PIL).
Usage: python3 labels.py <outdir>

Text comes from the same values as ThemeSpec (catalogue number, name, two spec lines) and
the brand name, so a rename is a re-run plus a re-render."""
import os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

BRAND = "Clack"
THEMES = [
    dict(id="typewriter", number=1, name="Typewriter", lines=["Portable, c. 1960", "48 keys · 1 bell"], stamp="FRAGILE"),
    dict(id="mechanical", number=2, name="Mechanical", lines=["Cream caps, c. 1985", "Clicky switches"], stamp="HANDLE WITH CARE"),
]
out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/labels"
os.makedirs(out, exist_ok=True)

SERIF = "/System/Library/Fonts/NewYork.ttf"
MONO = "/System/Library/Fonts/SFNSMono.ttf"
PAPER = (246, 241, 230)
INK = (26, 25, 23)
INK3 = (138, 133, 124)
RED = (157, 28, 31)


def font(path, size, weight=None):
    f = ImageFont.truetype(path, size)
    if weight is not None:
        try:
            f.set_variation_by_axes([weight])
        except Exception:
            pass
    return f


def tracked(draw, xy, text, f, fill, tracking):
    x, y = xy
    for ch in text:
        draw.text((x, y), ch, font=f, fill=fill)
        x += draw.textlength(ch, font=f) + tracking


def label(t):
    W, H = 1200, 760
    im = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(im)
    tracked(d, (70, 70), f"{BRAND.upper()} · NO. {t['number']:02d}", font(MONO, 46, 700), INK3, 9)
    d.text((66, 150), t["name"], font=font(SERIF, 190, 400), fill=INK)
    for i, line in enumerate(t["lines"]):
        d.text((70, 440 + i * 74), line, font=font(MONO, 54, 400), fill=INK3)
    d.line([(70, 410), (W - 70, 410)], fill=(210, 204, 192), width=4)
    # paper grain so it isn't a flat sticker
    noise = Image.effect_noise((W, H), 18).convert("L").filter(ImageFilter.GaussianBlur(0.6))
    im = Image.composite(im, Image.new("RGB", (W, H), (236, 230, 216)), noise.point(lambda v: 255 - v // 6))
    im.save(os.path.join(out, f"label_{t['id']}.png"))


def stamp(text, color, name, size=(1400, 300)):
    """Rubber stamp: ink outline + letters, uneven coverage, transparent background."""
    W, H = size
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    f = font(MONO, 150, 700)
    tw = d.textlength(text, font=f) + 14 * len(text)
    s = min(1.0, (W - 120) / tw)
    f = font(MONO, int(150 * s), 700)
    tw = d.textlength(text, font=f) + 14 * s * len(text)
    d.rounded_rectangle([20, 20, W - 20, H - 20], radius=18, outline=(*color, 255), width=16)
    tracked(d, ((W - tw) / 2, (H - 150 * s) / 2 - 18 * s), text, f, (*color, 255), 14 * s)
    # worn ink: knock holes in the alpha with blurred noise
    n = Image.effect_noise((W, H), 90).convert("L").filter(ImageFilter.GaussianBlur(2))
    a = im.getchannel("A")
    a = Image.composite(a, Image.new("L", (W, H), 0), n.point(lambda v: 255 if v > 70 else int(v * 2)))
    im.putalpha(a.point(lambda v: int(v * 0.85)))
    im.save(os.path.join(out, f"stamp_{name}.png"))


for t in THEMES:
    label(t)
    stamp(t["stamp"], RED, t["id"])
stamp("IN THE WORKSHOP", (109, 86, 52), "workshop", (1600, 300))
print("labels in", out)
