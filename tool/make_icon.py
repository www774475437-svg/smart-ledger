"""Draws the app's icon (1024 px): a gold balance in a gold ring, on black touched with gold."""
import math
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 1024
K = 3  # drawn larger, then made smaller, for smooth edges
W = S * K
out = sys.argv[1] if len(sys.argv) > 1 else 'assets/images/icon.png'

# background: black with a warm gold light in the middle
bg = Image.new('RGB', (S, S), (14, 11, 6))
glow = Image.new('L', (S, S), 0)
ImageDraw.Draw(glow).ellipse((90, 60, S - 90, S - 120), fill=255)
glow = glow.filter(ImageFilter.GaussianBlur(170))
gold_tint = Image.new('RGB', (S, S), (92, 70, 26))
bg = Image.composite(gold_tint, bg, glow.point(lambda v: int(v * 0.62)))

# the drawing, as a white mask, then filled with a gold gradient
m = Image.new('L', (W, W), 0)
d = ImageDraw.Draw(m)
def P(x): return int(x * K)
lw = P(26)
cx = S / 2

# the ring
r = 392
d.ellipse((P(cx - r), P(512 - r), P(cx + r), P(512 + r)), outline=255, width=P(20))
r2 = 352
d.ellipse((P(cx - r2), P(512 - r2), P(cx + r2), P(512 + r2)), outline=255, width=P(6))

# the post, its top and its base
top, beamY, baseY = 268, 330, 748
d.line((P(cx), P(top + 30), P(cx), P(baseY)), fill=255, width=lw)
d.ellipse((P(cx - 26), P(top - 4), P(cx + 26), P(top + 48)), fill=255)
d.rounded_rectangle((P(cx - 150), P(baseY - 6), P(cx + 150), P(baseY + 30)), radius=P(16), fill=255)
d.rounded_rectangle((P(cx - 70), P(baseY - 44), P(cx + 70), P(baseY - 6)), radius=P(12), fill=255)

# the beam
bl = 230
d.line((P(cx - bl), P(beamY), P(cx + bl), P(beamY)), fill=255, width=lw)
for sx in (-1, 1):
    x = cx + sx * bl
    d.ellipse((P(x - 18), P(beamY - 18), P(x + 18), P(beamY + 18)), fill=255)
    # the chains and the pan
    panY = 560
    d.line((P(x), P(beamY), P(x - 95), P(panY)), fill=255, width=P(10))
    d.line((P(x), P(beamY), P(x + 95), P(panY)), fill=255, width=P(10))
    d.chord((P(x - 120), P(panY - 70), P(x + 120), P(panY + 70)), 0, 180, fill=255)

# a gold that shines a little more at the top
grad = Image.new('RGB', (W, W))
gd = ImageDraw.Draw(grad)
c1, c2, c3 = (250, 226, 150), (214, 170, 78), (160, 116, 40)
for y in range(W):
    t = y / W
    a, b, k = (c1, c2, t / 0.5) if t < 0.5 else (c2, c3, (t - 0.5) / 0.5)
    gd.line((0, y, W, y), fill=tuple(int(a[i] + (b[i] - a[i]) * k) for i in range(3)))
gold = grad.resize((S, S), Image.LANCZOS)
mask = m.resize((S, S), Image.LANCZOS)

# a soft gold shine behind the drawing
shine = mask.filter(ImageFilter.GaussianBlur(14)).point(lambda v: int(v * 0.35))
img = Image.composite(Image.new('RGB', (S, S), (200, 150, 60)), bg, shine)
img = Image.composite(gold, img, mask)
img.save(out)
print('icon written', out)
