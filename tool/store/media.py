#!/usr/bin/env python3
"""The store pictures of «دفتر الحسابات الذكي» in every language of the app.

1. The website (gh-pages, in site/smart-ledger) is opened on each screen over a made-up book whose
   people carry names of that language («?shot=…&lang=…»), and the screen is taken.
2. Each screen is set in a phone on a warm page with a short title in that language:
   App Store 1320×2868 (iPhone 6.9") and Google Play 1080×1920.

Written to store-media/<lang>/apple/NN-shot.png, store-media/<lang>/play/NN-shot.png and
store-media/<lang>/raw/shot.png."""
import base64, functools, http.server, io, os, pathlib, sys, threading, time

from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / 'store-media'
PORT = 8766
LANGS = sys.argv[1].split(',') if len(sys.argv) > 1 else ['ar', 'en', 'ur', 'hi', 'bn', 'zh', 'tr', 'fr', 'id']

# (screen, title, line) in the order of the store; «quick» only where the app understands speech-like writing
SHOTS = ['accounts', 'quick', 'shop', 'pays', 'statement', 'cash', 'entry', 'reports', 'reminders']

T = {
    'ar': {
        'accounts': ('كل حساباتك في مكان واحد', 'ما لك عند الناس وما عليك لهم، بكل العملات'),
        'quick': ('اكتب كما تتكلم', 'يفهمها الدفتر ويسجّلها وحده'),
        'shop': ('وضع التاجر', 'محلّك، وزبائنك، وعلامة «تاجر موثوق»'),
        'pays': ('طرق الدفع', 'زبونك ينسخ رقم حسابك ويدفع لك مباشرة'),
        'statement': ('كشف حساب واضح', 'أرسله بواتساب أو PDF، وزبونك يُقرّ به برابط'),
        'cash': ('الصندوق', 'دخلك ومصروفك، وأين ذهب المال'),
        'entry': ('قيدٌ جديد في ثوانٍ', 'المبلغ والعملة والتاريخ وصورة الإيصال'),
        'reports': ('تقارير بلمسة', 'كل عملة، وكل شهر، وكل مجموعة'),
        'reminders': ('لا يفوتك موعد السداد', 'تذكيرات وأقساط تصلك في وقتها'),
    },
    'en': {
        'accounts': ('All your accounts in one place', 'Who owes you and whom you owe, in every currency'),
        'quick': ('Write the way you talk', 'The ledger understands it and records it'),
        'shop': ('Merchant mode', 'Your shop, your customers, and a «Trusted merchant» badge'),
        'pays': ('Ways to pay you', 'Customers copy your account and pay you directly'),
        'statement': ('Clear statements', 'Send by WhatsApp or PDF; customers confirm by link'),
        'cash': ('Cashbox', 'Your income, your expenses, and where the money went'),
        'entry': ('A new entry in seconds', 'Amount, currency, date and a photo of the receipt'),
        'reports': ('Reports at a touch', 'Every currency, every month, every group'),
        'reminders': ('Never miss a due date', 'Reminders and instalments right on time'),
    },
    'ur': {
        'accounts': ('آپ کے سارے حساب ایک جگہ', 'لوگوں پر آپ کا کیا ہے اور آپ پر کیا، ہر کرنسی میں'),
        'quick': ('جیسے بولتے ہیں ویسے لکھیں', 'کھاتہ خود سمجھ کر درج کر لیتا ہے'),
        'shop': ('تاجر موڈ', 'آپ کی دکان، گاہک، اور «قابلِ اعتماد تاجر» کا نشان'),
        'pays': ('ادائیگی کے طریقے', 'گاہک آپ کا نمبر کاپی کر کے سیدھا آپ کو دیتا ہے'),
        'statement': ('واضح حساب نامہ', 'واٹس ایپ یا PDF سے بھیجیں، گاہک لنک سے تصدیق کرے'),
        'cash': ('گلّہ', 'آمدنی، خرچ، اور پیسہ کہاں گیا'),
        'entry': ('نیا اندراج سیکنڈوں میں', 'رقم، کرنسی، تاریخ اور رسید کی تصویر'),
        'reports': ('ایک لمس میں رپورٹیں', 'ہر کرنسی، ہر مہینہ، ہر گروپ'),
        'reminders': ('ادائیگی کی تاریخ نہ بھولیں', 'یاد دہانیاں اور قسطیں بروقت'),
    },
    'hi': {
        'accounts': ('आपके सारे हिसाब एक जगह', 'किस पर आपका बाकी है और आप पर किसका, हर मुद्रा में'),
        'quick': ('जैसे बोलते हैं वैसे लिखें', 'खाता खुद समझकर दर्ज कर लेता है'),
        'shop': ('व्यापारी मोड', 'आपकी दुकान, ग्राहक, और «भरोसेमंद व्यापारी» का निशान'),
        'pays': ('भुगतान के तरीके', 'ग्राहक आपका नंबर कॉपी करके सीधे आपको भुगतान करे'),
        'statement': ('साफ़ खाता विवरण', 'WhatsApp या PDF से भेजें, ग्राहक लिंक से पुष्टि करे'),
        'cash': ('गल्ला', 'आमदनी, खर्च, और पैसा कहाँ गया'),
        'entry': ('नई एंट्री सेकंडों में', 'रकम, मुद्रा, तारीख और रसीद की फ़ोटो'),
        'reports': ('एक टच में रिपोर्ट', 'हर मुद्रा, हर महीना, हर समूह'),
        'reminders': ('भुगतान की तारीख न छूटे', 'रिमाइंडर और किस्तें समय पर'),
    },
    'bn': {
        'accounts': ('সব হিসাব এক জায়গায়', 'কে আপনার কাছে ঋণী আর আপনি কার কাছে, সব মুদ্রায়'),
        'quick': ('যেভাবে বলেন সেভাবে লিখুন', 'খাতা নিজেই বুঝে লিখে নেয়'),
        'shop': ('ব্যবসায়ী মোড', 'আপনার দোকান, ক্রেতা, আর «বিশ্বস্ত ব্যবসায়ী» চিহ্ন'),
        'pays': ('পেমেন্টের উপায়', 'ক্রেতা আপনার নম্বর কপি করে সরাসরি আপনাকে দেন'),
        'statement': ('পরিষ্কার হিসাব বিবরণী', 'WhatsApp বা PDF-এ পাঠান, ক্রেতা লিংকে নিশ্চিত করেন'),
        'cash': ('ক্যাশবাক্স', 'আয়, খরচ, আর টাকা কোথায় গেল'),
        'entry': ('নতুন এন্ট্রি কয়েক সেকেন্ডে', 'টাকা, মুদ্রা, তারিখ আর রসিদের ছবি'),
        'reports': ('এক ছোঁয়ায় রিপোর্ট', 'প্রতিটি মুদ্রা, প্রতি মাস, প্রতিটি দল'),
        'reminders': ('পরিশোধের তারিখ ভুলবেন না', 'রিমাইন্ডার আর কিস্তি সময়মতো'),
    },
    'zh': {
        'accounts': ('所有账目一处掌握', '谁欠你、你欠谁，支持所有货币'),
        'quick': ('像说话一样记账', '账本自动理解并记录'),
        'shop': ('商家模式', '你的店铺、顾客和“可信商家”标志'),
        'pays': ('收款方式', '顾客复制你的账号，直接付款给你'),
        'statement': ('清晰的对账单', '通过 WhatsApp 或 PDF 发送，顾客点链接确认'),
        'cash': ('钱箱', '收入、支出，钱花在哪里一目了然'),
        'entry': ('几秒记一笔', '金额、货币、日期和收据照片'),
        'reports': ('一键报表', '每种货币、每个月、每个分组'),
        'reminders': ('不错过还款日', '提醒和分期按时送达'),
    },
    'tr': {
        'accounts': ('Tüm hesaplarınız tek yerde', 'Kimden alacaklı, kime borçlusunuz; her para biriminde'),
        'quick': ('Konuşur gibi yazın', 'Defter anlar ve kendisi kaydeder'),
        'shop': ('Esnaf modu', 'Dükkânınız, müşterileriniz ve «Güvenilir esnaf» rozeti'),
        'pays': ('Ödeme yolları', 'Müşteri hesap numaranızı kopyalar, doğrudan size öder'),
        'statement': ('Net hesap dökümü', 'WhatsApp veya PDF ile gönderin; müşteri bağlantıyla onaylar'),
        'cash': ('Kasa', 'Geliriniz, gideriniz ve paranın nereye gittiği'),
        'entry': ('Saniyeler içinde yeni kayıt', 'Tutar, para birimi, tarih ve fiş fotoğrafı'),
        'reports': ('Tek dokunuşla raporlar', 'Her para birimi, her ay, her grup'),
        'reminders': ('Ödeme gününü kaçırmayın', 'Hatırlatmalar ve taksitler zamanında'),
    },
    'fr': {
        'accounts': ('Tous vos comptes au même endroit', 'Qui vous doit et à qui vous devez, en toute devise'),
        'quick': ('Écrivez comme vous parlez', 'Le carnet comprend et enregistre tout seul'),
        'shop': ('Mode commerçant', 'Votre boutique, vos clients et le badge «Commerçant de confiance»'),
        'pays': ('Moyens de paiement', 'Le client copie votre compte et vous paie directement'),
        'statement': ('Des relevés clairs', 'Envoyez par WhatsApp ou PDF ; le client confirme par lien'),
        'cash': ('La caisse', 'Vos recettes, vos dépenses, et où va l\'argent'),
        'entry': ('Une écriture en quelques secondes', 'Montant, devise, date et photo du reçu'),
        'reports': ('Des rapports d\'un geste', 'Chaque devise, chaque mois, chaque groupe'),
        'reminders': ('Ne ratez aucune échéance', 'Rappels et mensualités à l\'heure'),
    },
    'id': {
        'accounts': ('Semua catatan di satu tempat', 'Siapa berutang pada Anda dan sebaliknya, semua mata uang'),
        'quick': ('Tulis seperti bicara', 'Buku memahami dan mencatat sendiri'),
        'shop': ('Mode pedagang', 'Toko, pelanggan, dan lencana «Pedagang tepercaya»'),
        'pays': ('Cara pembayaran', 'Pelanggan menyalin rekening Anda dan membayar langsung'),
        'statement': ('Laporan rekening yang jelas', 'Kirim lewat WhatsApp atau PDF; pelanggan konfirmasi lewat tautan'),
        'cash': ('Kas', 'Pemasukan, pengeluaran, dan ke mana uang pergi'),
        'entry': ('Catatan baru dalam detik', 'Jumlah, mata uang, tanggal, dan foto struk'),
        'reports': ('Laporan sekali sentuh', 'Setiap mata uang, setiap bulan, setiap grup'),
        'reminders': ('Jangan lewatkan jatuh tempo', 'Pengingat dan cicilan tepat waktu'),
    },
}
RTL = {'ar', 'ur'}

# the app's name and one line, for the wide picture at the top of the Google Play page
FEAT = {
    'ar': ('دفتر الحسابات الذكي', 'ديونك ومحلّك في دفتر واحد'), 'en': ('Smart Ledger', 'Your debts and your shop in one book'),
    'ur': ('سمارٹ کھاتہ بک', 'ادھار اور دکان ایک کھاتے میں'), 'hi': ('स्मार्ट खाता', 'उधार और दुकान एक खाते में'),
    'bn': ('স্মার্ট খাতা', 'বাকি আর দোকান এক খাতায়'), 'zh': ('智能账本', '借贷和店铺，一本账'),
    'tr': ('Akıllı Defter', 'Veresiye ve dükkân tek defterde'), 'fr': ('Registre intelligent', 'Vos dettes et votre boutique, un seul carnet'),
    'id': ('Buku Kas Pintar', 'Utang dan toko di satu buku'),
}


def feature(b, lang, d):
    name, line = FEAT[lang]
    rtl = lang in RTL
    shot = d / 'raw' / 'shop.png'
    html = f'''<!doctype html><html dir="{'rtl' if rtl else 'ltr'}"><head><meta charset="utf-8"><style>
@font-face{{font-family:T;src:url(data:font/ttf;base64,{b64(ROOT / 'assets/fonts/Tajawal-Bold.ttf')});font-weight:800}}
html,body{{margin:0;width:1024px;height:500px;overflow:hidden}}
body{{font-family:T,'Noto Sans','Noto Sans Devanagari','Noto Sans Bengali','Noto Sans CJK SC',sans-serif;background:radial-gradient(90% 120% at 30% 20%,#24563F,#0B1F17);color:#fff;display:flex;align-items:center;gap:40px;padding:0 60px;box-sizing:border-box}}
.ic{{width:150px;height:150px;border-radius:34px;background:url(data:image/png;base64,{b64(ROOT / 'assets/images/icon.png')}) center/cover;box-shadow:0 20px 50px rgba(0,0,0,.5),0 0 0 3px #C9A24A;flex:none}}
.tx{{flex:1}}h1{{margin:0;font-size:54px;font-weight:800;line-height:1.2}}p{{margin:14px 0 0;font-size:28px;color:#F0CF78;font-weight:800}}
.ph{{width:210px;height:455px;border-radius:34px;background:#111;padding:7px;box-shadow:0 0 0 2px #C9A24A;margin-top:150px;transform:rotate({'-' if rtl else ''}8deg);flex:none}}
.ph img{{width:100%;height:100%;object-fit:cover;object-position:top;border-radius:28px}}
</style></head><body><div class="ic"></div><div class="tx"><h1>{name}</h1><p>{line}</p></div>
<div class="ph"><img src="data:image/png;base64,{b64(shot)}"></div></body></html>'''
    c = b.new_context(viewport={'width': 1024, 'height': 500}, device_scale_factor=1)
    pg = c.new_page()
    pg.set_content(html, wait_until='load')
    pg.wait_for_timeout(400)
    pg.screenshot(path=str(d / 'feature.png'))
    c.close()


def serve():
    class Q(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a):
            pass

    h = functools.partial(Q, directory=str(ROOT / 'site'))
    http.server.ThreadingHTTPServer.allow_reuse_address = True
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORT), h)
    threading.Thread(target=srv.serve_forever, daemon=True).start()


def b64(p):
    return base64.b64encode(pathlib.Path(p).read_bytes()).decode()


def frame(lang, raw_png, title, sub, w, h):
    """One store picture: the title, its line, and the screen in a phone, on the app's warm page."""
    rtl = lang in RTL
    fam = "T, 'Noto Sans', 'Noto Sans Devanagari', 'Noto Sans Bengali', 'Noto Sans CJK SC', sans-serif"
    phone_h = h * 0.78
    phone_w = phone_h * 1170 / 2532
    big = round(w * (0.088 if w < 400 else 0.09))
    return f'''<!doctype html><html dir="{'rtl' if rtl else 'ltr'}" lang="{lang}"><head><meta charset="utf-8"><style>
@font-face{{font-family:T;src:url(data:font/ttf;base64,{b64(ROOT / 'assets/fonts/Tajawal-Bold.ttf')});font-weight:800}}
@font-face{{font-family:T;src:url(data:font/ttf;base64,{b64(ROOT / 'assets/fonts/Tajawal-Medium.ttf')});font-weight:500}}
html,body{{margin:0;width:{w}px;height:{h}px;overflow:hidden}}
body{{font-family:{fam};background:radial-gradient(120% 70% at 50% 0%,#FFF9EC 0%,#F4E8CC 55%,#E9D7AE 100%);display:flex;flex-direction:column;align-items:center}}
h1{{margin:{round(h*0.055)}px {round(w*0.06)}px 0;font-size:{big}px;font-weight:800;color:#2A2117;text-align:center;line-height:1.25}}
p{{margin:{round(h*0.012)}px {round(w*0.08)}px 0;font-size:{round(big*0.47)}px;font-weight:500;color:#7A6545;text-align:center;line-height:1.55}}
.phone{{flex:none;margin-top:{round(h*0.035)}px;width:{phone_w:.0f}px;height:{phone_h:.0f}px;border-radius:{round(phone_w*0.15)}px;background:#1F1B16;padding:{round(phone_w*0.03)}px;box-shadow:0 30px 60px rgba(90,60,10,.28),0 0 0 1.5px #C9A24A}}
.phone img{{width:100%;height:100%;object-fit:cover;object-position:top;border-radius:{round(phone_w*0.125)}px;display:block}}
</style></head><body><h1>{title}</h1><p>{sub}</p><div class="phone"><img src="data:image/png;base64,{base64.b64encode(raw_png).decode()}"></div></body></html>'''


def main():
    serve()
    with sync_playwright() as p:
        b = p.chromium.launch()
        if len(sys.argv) > 2 and sys.argv[2] == 'features':
            for lang in LANGS:
                feature(b, lang, OUT / lang)
                print(lang, 'feature', flush=True)
            b.close()
            return
        for lang in LANGS:
            d = OUT / lang
            for k in ('raw', 'apple', 'play'):
                (d / k).mkdir(parents=True, exist_ok=True)
            n = 0
            for shot in SHOTS:
                if shot == 'quick' and lang not in ('ar', 'en'):
                    continue
                ctx = b.new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=3, locale=lang)
                pg = ctx.new_page()
                pg.goto(f'http://127.0.0.1:{PORT}/smart-ledger/?shot={shot}&lang={lang}', wait_until='networkidle')
                pg.wait_for_selector('flutter-view, flt-glass-pane', state='attached', timeout=60000)
                time.sleep(9)  # the app opens, the screen slides in, the fonts of the language arrive
                raw = pg.screenshot()
                ctx.close()
                (d / 'raw' / f'{shot}.png').write_bytes(raw)
                n += 1
                title, sub = T[lang][shot]
                for kind, (w, h, scale) in {'apple': (440, 956, 3), 'play': (360, 640, 3)}.items():
                    c2 = b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=scale)
                    pg2 = c2.new_page()
                    pg2.set_content(frame(lang, raw, title, sub, w, h), wait_until='load')
                    pg2.wait_for_timeout(500)
                    png = pg2.screenshot()
                    c2.close()
                    Image.open(io.BytesIO(png)).convert('RGB').save(d / kind / f'{n:02d}-{shot}.png', optimize=True)
                print(lang, n, shot, flush=True)
            feature(b, lang, d)
        b.close()


if __name__ == '__main__':
    main()
