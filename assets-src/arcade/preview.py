"""Contact sheet of composited arcade assets over a deck-like colour, 3x zoom.
Usage: python3 preview.py <assetdir> <out.png>"""
import sys, glob
from PIL import Image

d, out = sys.argv[1], sys.argv[2]
files = sorted(glob.glob(f"{d}/ar_*.png"))
ims = [Image.open(f).convert("RGBA") for f in files]
cell = max(max(i.width, i.height) for i in ims)
cols = 6
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGBA", (cols * cell, rows * cell), (36, 28, 78, 255))
for k, im in enumerate(ims):
    x, y = (k % cols) * cell, (k // cols) * cell
    sheet.alpha_composite(im, (x + (cell - im.width) // 2, y + (cell - im.height) // 2))
sheet = sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST)
sheet.save(out)
print("\n".join(f"{k}: {f.split('/')[-1]}" for k, f in enumerate(files)))
