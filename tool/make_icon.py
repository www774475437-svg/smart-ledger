"""Draws the gold icon of the app (1024 px) into assets/images/icon.png."""
from PIL import Image, ImageDraw, ImageFilter
import math, sys

S = 1024
out = sys.argv[1] if len(sys.argv) > 1 else 'assets/images/icon.png'

# gold background: a soft diagonal gradient with a light from the top
bg = Image.new('RGB', (S, S))
px = bg.load()
c1, c2, c3 = (246, 222, 150), (214, 172, 82), (150, 108, 36)
for y in range(S):
    for x in range(S):
        t = (x * 0.35 + y * 0.65) / S
        if t < 0.5:
            k = t / 0.5; a, b = c1, c2
        else:
            k = (t - 0.5) / 0.5; a, b = c2, c3
        px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * k) for i in range(3))
img = bg.convert('RGBA')

# a gentle shine at the top
shine = Image.new('RGBA', (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(shine)
d.ellipse((-200, -520, S + 200, 430), fill=(255, 255, 255, 46))
img = Image.alpha_composite(img, shine.filter(ImageFilter.GaussianBlur(40)))

# the book's shadow
sh = Image.new('RGBA', (S, S), (0, 0, 0, 0))
ds = ImageDraw.Draw(sh)
bx0, by0, bx1, by1 = 250, 215, 790, 830
ds.rounded_rectangle((bx0 + 18, by0 + 34, bx1 + 18, by1 + 34), 54, fill=(70, 45, 5, 120))
img = Image.alpha_composite(img, sh.filter(ImageFilter.GaussianBlur(26)))

d = ImageDraw.Draw(img)
# pages edge (cream) under the cover
d.rounded_rectangle((bx0 + 14, by0 + 22, bx1 + 6, by1 + 14), 50, fill=(236, 226, 200))
# the cover: deep brown-gold leather
d.rounded_rectangle((bx0, by0, bx1, by1), 54, fill=(92, 62, 20))
# the spine on the right (Arabic books open from the right)
d.rounded_rectangle((bx1 - 96, by0, bx1, by1), 54, fill=(70, 46, 12))
d.rectangle((bx1 - 96, by0, bx1 - 60, by1), fill=(70, 46, 12))
for yy in (by0 + 110, by1 - 110):
    d.rectangle((bx1 - 96, yy - 9, bx1, yy + 9), fill=(214, 172, 82))
# the label on the cover, in gold, with ruled lines (a ledger)
lx0, ly0, lx1, ly1 = bx0 + 70, by0 + 120, bx1 - 160, by0 + 400
d.rounded_rectangle((lx0, ly0, lx1, ly1), 26, outline=(226, 190, 104), width=12)
for i, yy in enumerate((ly0 + 75, ly0 + 140, ly0 + 205)):
    d.line((lx0 + 45, yy, lx1 - 45, yy), fill=(226, 190, 104), width=12)
# the balance mark below: two arrows, up (green-gold) and down
cx, cy = (bx0 + bx1 - 96) // 2, by1 - 118
r = 72
d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(226, 190, 104), width=12)
# up arrow (left) and down arrow (right) inside the circle
def arrow(x, up):
    y0, y1 = (cy + 38, cy - 38) if up else (cy - 38, cy + 38)
    d.line((x, y0, x, y1), fill=(226, 190, 104), width=12)
    s = -1 if up else 1
    d.polygon([(x - 22, y1 - s * 20), (x + 22, y1 - s * 20), (x, y1 + s * 6)], fill=(226, 190, 104))
arrow(cx - 22, True)
arrow(cx + 22, False)

img.convert('RGB').save(out)
print('icon written', out)
