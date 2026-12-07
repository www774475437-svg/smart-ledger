"""Gives the website the app's name, gold icon and colours, and an Arabic page."""
import json
import pathlib

from PIL import Image

web = pathlib.Path('web')
idx = web / 'index.html'
h = idx.read_text()
h = h.replace('<html>', '<html lang="ar" dir="rtl">')
import re
h = re.sub(r'<title>.*?</title>', '<title>دفتر الحسابات الذكي</title>', h, flags=re.S)
h = re.sub(r'<meta name="description" content="[^"]*">', '<meta name="description" content="دفتر الحسابات الذكي: عنده لي وعندي له، كشوف الحسابات والتقارير">', h)
h = h.replace('content="smart_ledger"', 'content="دفتر الحسابات"')
if 'theme-color' not in h:
    h = h.replace('</head>', '  <meta name="theme-color" content="#F2F2F7">\n</head>')
idx.write_text(h)

mf = web / 'manifest.json'
j = json.loads(mf.read_text())
j.update({'name': 'دفتر الحسابات الذكي', 'short_name': 'دفتر الحسابات', 'background_color': '#F2F2F7', 'theme_color': '#C9A24A', 'dir': 'rtl', 'lang': 'ar',
          'description': 'دفتر الحسابات الذكي'})
mf.write_text(json.dumps(j, ensure_ascii=False, indent=2))

src = Image.open('assets/images/icon.png').convert('RGBA')
for name, n in [('Icon-192.png', 192), ('Icon-512.png', 512), ('Icon-maskable-192.png', 192), ('Icon-maskable-512.png', 512)]:
    src.resize((n, n), Image.LANCZOS).save(web / 'icons' / name)
src.resize((180, 180), Image.LANCZOS).save(web / 'apple-touch-icon.png')
src.resize((32, 32), Image.LANCZOS).save(web / 'favicon.png')
if 'apple-touch-icon.png' not in h:
    h = idx.read_text().replace('</head>', '  <link rel="apple-touch-icon" href="apple-touch-icon.png">\n</head>')
    idx.write_text(h)
print('web patched')
