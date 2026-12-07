"""Draws the app icon (1024 px): his gold $ with an arrow of lines, on black touched with gold."""
import sys
from PIL import Image, ImageDraw, ImageFilter
S=1024; K=3; W=S*K
P=lambda x:int(x*K)
# background: black touched with gold
bg=Image.new('RGB',(S,S),(16,12,6))
g=Image.new('L',(S,S),0); ImageDraw.Draw(g).ellipse((60,40,S-60,S-80),fill=255)
g=g.filter(ImageFilter.GaussianBlur(190))
bg=Image.composite(Image.new('RGB',(S,S),(96,72,26)),bg,g.point(lambda v:int(v*.6)))
# the round plate: black with a little more gold
plate=Image.new('L',(S,S),0); ImageDraw.Draw(plate).ellipse((152,152,872,872),fill=255)
bg=Image.composite(Image.new('RGB',(S,S),(34,26,12)),bg,plate)
m=Image.new('L',(W,W),0); d=ImageDraw.Draw(m)
cx=512; R=94; top=418; bot=top+2*R
lw=P(13)
# the plate's gold rim
d.ellipse((P(152),P(152),P(872),P(872)),outline=255,width=P(14))
# the S of parallel lines
for o in (-44,-22,0,22,44):
    rt=R+o; rb=R-o
    d.arc((P(cx-rt),P(top-rt),P(cx+rt),P(top+rt)),start=90,end=325,fill=255,width=lw)
    d.arc((P(cx-rb),P(bot-rb),P(cx+rb),P(bot+rb)),start=-90,end=145,fill=255,width=lw)
# above the S: two strokes (the shaft) and the head of the arrow made of lines
yt=top-R-44
yb=bot+R+44
# the two strokes of the dollar run through the S from the arrow's head to its feathers
for dx in (-11,11):
    d.line((P(cx+dx),P(yt-86),P(cx+dx),P(yb+100)),fill=255,width=P(9))
for k in range(3):
    y=yt-50-k*24
    tip=(P(cx),P(y-44))
    d.line((P(cx-62),P(y))+tip,fill=255,width=P(11))
    d.line((P(cx+62),P(y))+tip,fill=255,width=P(11))
    d.ellipse((P(cx-5.5),P(y-49.5),P(cx+5.5),P(y-38.5)),fill=255)
# under the S: the same two strokes, then the lines turned upward like the feathers of an arrow
yb=bot+R+44

for k in range(3):
    tipy=yb+50+k*30
    tip=(P(cx),P(tipy))
    d.line((P(cx-84),P(tipy+60))+tip,fill=255,width=P(12))
    d.line((P(cx+84),P(tipy+60))+tip,fill=255,width=P(12))
    d.ellipse((P(cx-6),P(tipy-6),P(cx+6),P(tipy+6)),fill=255)
# gold gradient through the drawing
gr=Image.new('RGB',(W,W)); gd=ImageDraw.Draw(gr)
c1,c2,c3=(250,226,150),(214,170,78),(160,116,40)
for y in range(W):
    t=y/W; a,b,k=(c1,c2,t/.5) if t<.5 else (c2,c3,(t-.5)/.5)
    gd.line((0,y,W,y),fill=tuple(int(a[i]+(b[i]-a[i])*k) for i in range(3)))
gold=gr.resize((S,S),Image.LANCZOS); mask=m.resize((S,S),Image.LANCZOS)
sh=mask.filter(ImageFilter.GaussianBlur(12)).point(lambda v:int(v*.3))
img=Image.composite(Image.new('RGB',(S,S),(200,150,60)),bg,sh)
Image.composite(gold,img,mask).save(sys.argv[1] if len(sys.argv) > 1 else 'assets/images/icon.png')
