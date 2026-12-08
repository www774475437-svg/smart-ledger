#!/usr/bin/env python3
"""The App Store pictures of «دفتر الحسابات الذكي»: each of the app's own screens (from the welcome pages'
pictures) on a warm page with a short title, 1320×2868 (iPhone 6.9")."""
import base64, os, pathlib
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / 'store-shots'
SHOTS = [
    ('accounts', 'كل حساباتك في مكان واحد', 'ما لك عند الناس، وما عليك لهم، بكل العملات'),
    ('quick', 'اكتب كما تتكلم', '«عند ناصر 50 دولار حق الباقة» فيفهمها الدفتر ويسجّلها'),
    ('entry', 'قيدٌ جديد في ثوانٍ', 'المبلغ والعملة والتاريخ وصورة الإيصال'),
    ('statement', 'كشف حساب واضح', 'أرسله بواتساب أو PDF أو إكسل، وذكّر صاحبك بلطف'),
    ('reports', 'تقارير بلمسة', 'كل عملة، وكل شهر، وكل مجموعة'),
    ('reminders', 'لا يفوتك موعد السداد', 'تنبيهات وأقساط تصلك في وقتها'),
    ('rates', 'سعر صرف اليوم', 'مجموع حساباتك كلها بعملة واحدة'),
]


def font(w):
    return base64.b64encode((ROOT / f'assets/fonts/Tajawal-{w}.ttf').read_bytes()).decode()


def page(shot, title, sub):
    img = base64.b64encode((ROOT / f'assets/shots/ar/{shot}.webp').read_bytes()).decode()
    return f'''<!doctype html><html dir="rtl"><head><meta charset="utf-8"><style>
@font-face{{font-family:T;src:url(data:font/ttf;base64,{font('ExtraBold')});font-weight:800}}
@font-face{{font-family:T;src:url(data:font/ttf;base64,{font('Medium')});font-weight:500}}
html,body{{margin:0;width:440px;height:956px;overflow:hidden}}
body{{font-family:T;background:radial-gradient(120% 70% at 50% 0%,#FFF9EC 0%,#F4E8CC 55%,#E9D7AE 100%);display:flex;flex-direction:column;align-items:center}}
h1{{margin:64px 24px 0;font-size:40px;font-weight:800;color:#2A2117;text-align:center;line-height:1.25}}
p{{margin:14px 34px 0;font-size:19px;font-weight:500;color:#7A6545;text-align:center;line-height:1.6}}
.phone{{margin-top:34px;width:330px;height:714px;border-radius:52px;background:#1F1B16;padding:10px;box-shadow:0 30px 60px rgba(90,60,10,.28),0 0 0 1.5px #C9A24A}}
.phone img{{width:100%;height:100%;object-fit:cover;object-position:top;border-radius:43px;display:block}}
</style></head><body><h1>{title}</h1><p>{sub}</p><div class="phone"><img src="data:image/webp;base64,{img}"></div></body></html>'''


def main():
    OUT.mkdir(exist_ok=True)
    with sync_playwright() as p:
        b = p.chromium.launch()
        ctx = b.new_context(viewport={'width': 440, 'height': 956}, device_scale_factor=3)
        pg = ctx.new_page()
        for i, (shot, title, sub) in enumerate(SHOTS, 1):
            pg.set_content(page(shot, title, sub), wait_until='load')
            pg.wait_for_timeout(600)
            pg.screenshot(path=str(OUT / f'{i}-{shot}.png'))
            print('made', i, shot)


if __name__ == '__main__':
    main()
