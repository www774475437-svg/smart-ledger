#!/usr/bin/env python3
"""The films of «دفتر الحسابات الذكي», in every language, made from the store pictures (store-media/<lang>/raw).

  short: about 28 s, for the App Store preview (886×1920) and to share (1080×1920). It opens with
         «وضع التاجر» being switched on, then the strongest things of the app.
  long:  every feature in motion, with words on each, for an ad (1080×1920).

Each frame is drawn by the browser from one page (the phone, its tilt, the words, the notice that
drops in), then the frames go to ffmpeg. Written to store-media/<lang>/video/."""
import base64, json, pathlib, subprocess, sys, time

from playwright.sync_api import sync_playwright

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from media import T, RTL  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
MEDIA = ROOT / 'store-media'
SITE = ROOT / 'site' / 'smart-ledger' / 'c.html'
if not SITE.exists():
    SITE = ROOT / 'tool' / 'site' / 'c.html'
FPS = 30

NAMES = {  # the customer and the brother, as in the made-up book of each language
    'ar': ('ناصر', 'محمد أخي'), 'en': ('John Carter', 'Mike (brother)'), 'ur': ('احمد رضا', 'عمران بھائی'),
    'hi': ('सुरेश कुमार', 'राहुल भाई'), 'bn': ('করিম উদ্দিন', 'রাকিব ভাই'), 'zh': ('张明', '王伟（哥哥）'),
    'tr': ('Mustafa Yılmaz', 'Mehmet abi'), 'fr': ('Jean Martin', 'Pierre (frère)'), 'id': ('Agus Santoso', 'Budi (kakak)'),
}
SHOP = {'ar': 'بقالة الأمانة', 'en': "John's Market", 'ur': 'امانت جنرل اسٹور', 'hi': 'शर्मा किराना', 'bn': 'আমানত স্টোর',
        'zh': '诚信杂货店', 'tr': 'Güven Market', 'fr': 'Épicerie Martin', 'id': 'Toko Amanah'}

# the words of the films that are not on the store pictures
W = {
    'ar': dict(app='دفتر الحسابات الذكي', tag='حساباتك ومحلّك في جيبك', mm='وضع التاجر', mmsub='شغّله بلمسة، فيصير الدفتر دفتر محلّك',
               on='مفعّل', link='زبونك يُقرّ بالرصيد', linksub='يفتح الرابط بلا تطبيق، فيوافق أو يعترض على كل قيد',
               notice='{0} أقرّ برصيده ✓', noticeApp='دفتر الحسابات', now='الآن', end='حمّله الآن', endsub='مجانًا على الآيفون والأندرويد',
               auto='رسالة لزبونك وحدها', autosub='مع كل قيد، أو تذكيرًا إذا تأخر'),
    'en': dict(app='Smart Ledger', tag='Your accounts and your shop, in your pocket', mm='Merchant mode', mmsub='One touch turns the ledger into your shop\'s book',
               on='On', link='Customers confirm their balance', linksub='They open a link, no app needed, and agree or object to each entry',
               notice='{0} confirmed the balance ✓', noticeApp='Smart Ledger', now='now', end='Download now', endsub='Free on iPhone and Android',
               auto='A message to your customer, by itself', autosub='With every entry, or a reminder when late'),
    'ur': dict(app='سمارٹ کھاتہ بک', tag='آپ کا حساب اور دکان، آپ کی جیب میں', mm='تاجر موڈ', mmsub='ایک لمس سے کھاتہ آپ کی دکان کا ہو جاتا ہے',
               on='چالو', link='گاہک بقایا کی تصدیق کرتا ہے', linksub='بغیر ایپ لنک کھولے اور ہر اندراج پر ہاں یا اعتراض کرے',
               notice='{0} نے بقایا کی تصدیق کی ✓', noticeApp='سمارٹ کھاتہ بک', now='ابھی', end='ابھی ڈاؤن لوڈ کریں', endsub='آئی فون اور اینڈرائیڈ پر مفت',
               auto='گاہک کو پیغام خود بخود', autosub='ہر اندراج پر، یا دیر ہونے پر یاد دہانی'),
    'hi': dict(app='स्मार्ट खाता', tag='आपका हिसाब और दुकान, आपकी जेब में', mm='व्यापारी मोड', mmsub='एक टच में खाता आपकी दुकान का बन जाता है',
               on='चालू', link='ग्राहक बाकी की पुष्टि करे', linksub='बिना ऐप लिंक खोले और हर एंट्री पर हाँ या आपत्ति करे',
               notice='{0} ने बाकी की पुष्टि की ✓', noticeApp='स्मार्ट खाता', now='अभी', end='अभी डाउनलोड करें', endsub='iPhone और Android पर मुफ़्त',
               auto='ग्राहक को संदेश अपने आप', autosub='हर एंट्री पर, या देर होने पर रिमाइंडर'),
    'bn': dict(app='স্মার্ট খাতা', tag='আপনার হিসাব ও দোকান, আপনার পকেটে', mm='ব্যবসায়ী মোড', mmsub='এক ছোঁয়ায় খাতা হয়ে যায় আপনার দোকানের',
               on='চালু', link='ক্রেতা বাকি নিশ্চিত করেন', linksub='অ্যাপ ছাড়াই লিংক খুলে প্রতিটি এন্ট্রিতে হ্যাঁ বা আপত্তি',
               notice='{0} বাকি নিশ্চিত করেছেন ✓', noticeApp='স্মার্ট খাতা', now='এখন', end='এখনই ডাউনলোড করুন', endsub='iPhone ও Android-এ বিনামূল্যে',
               auto='ক্রেতাকে বার্তা নিজে থেকেই', autosub='প্রতি এন্ট্রিতে, বা দেরি হলে রিমাইন্ডার'),
    'zh': dict(app='智能账本', tag='账目和店铺，尽在口袋', mm='商家模式', mmsub='一键把账本变成你的店铺账本',
               on='已开启', link='顾客确认余额', linksub='无需安装应用，打开链接即可逐笔同意或提出异议',
               notice='{0} 已确认余额 ✓', noticeApp='智能账本', now='现在', end='立即下载', endsub='iPhone 和 Android 免费',
               auto='自动给顾客发信息', autosub='每记一笔，或逾期提醒'),
    'tr': dict(app='Akıllı Defter', tag='Hesaplarınız ve dükkânınız cebinizde', mm='Esnaf modu', mmsub='Tek dokunuşla defter dükkânınızın defteri olur',
               on='Açık', link='Müşteri bakiyeyi onaylar', linksub='Uygulamasız bağlantıyı açar, her kayda onay ya da itiraz eder',
               notice='{0} bakiyeyi onayladı ✓', noticeApp='Akıllı Defter', now='şimdi', end='Hemen indirin', endsub='iPhone ve Android\'de ücretsiz',
               auto='Müşteriye kendiliğinden mesaj', autosub='Her kayıtta, ya da gecikince hatırlatma'),
    'fr': dict(app='Registre intelligent', tag='Vos comptes et votre boutique, dans la poche', mm='Mode commerçant', mmsub='D\'un geste, le carnet devient celui de votre boutique',
               on='Activé', link='Le client confirme son solde', linksub='Il ouvre un lien, sans app, et accepte ou conteste chaque écriture',
               notice='{0} a confirmé son solde ✓', noticeApp='Registre intelligent', now='maintenant', end='Téléchargez-le', endsub='Gratuit sur iPhone et Android',
               auto='Un message au client, tout seul', autosub='À chaque écriture, ou un rappel en cas de retard'),
    'id': dict(app='Buku Kas Pintar', tag='Catatan dan toko Anda, di saku', mm='Mode pedagang', mmsub='Sekali sentuh, buku jadi buku toko Anda',
               on='Aktif', link='Pelanggan mengonfirmasi saldo', linksub='Buka tautan tanpa aplikasi, setujui atau bantah tiap catatan',
               notice='{0} mengonfirmasi saldo ✓', noticeApp='Buku Kas Pintar', now='baru saja', end='Unduh sekarang', endsub='Gratis di iPhone dan Android',
               auto='Pesan ke pelanggan, otomatis', autosub='Tiap catatan, atau pengingat saat terlambat'),
}


def b64(p):
    return base64.b64encode(pathlib.Path(p).read_bytes()).decode()


def link_picture(b, lang):
    """The customer's page (the link), over a made-up answer from the store's server."""
    out = MEDIA / lang / 'raw' / 'link.png'
    if out.exists() or not SITE.exists():
        return out if out.exists() else None
    cust, _ = NAMES[lang]
    now = int(time.time() * 1000)
    day = 86400000
    rows = [{'i': 'a', 'd': now - 12 * day, 'a': -360, 'c': '$', 't': 'SIM'},
            {'i': 'b', 'd': now - 6 * day, 'a': 300, 'c': '$', 't': '📱'},
            {'i': 'c', 'd': now - 2 * day, 'a': 500, 'c': '$', 't': '📱'},
            {'i': 'd', 'd': now - 3600000, 'a': 50, 'c': '$', 't': '📶'}]

    def enc(x):
        if isinstance(x, bool):
            return {'booleanValue': x}
        if isinstance(x, (int, float)):
            return {'integerValue': str(int(x))}
        if isinstance(x, str):
            return {'stringValue': x}
        if isinstance(x, list):
            return {'arrayValue': {'values': [enc(v) for v in x]}}
        return {'mapValue': {'fields': {k: enc(v) for k, v in x.items()}}}

    doc = {'k': 'c', 'n': cust, 'shop': SHOP[lang], 'tm': True, 'b': '550 $', 'lg': lang, 's': 0, 'rows': rows,
           'pm': [{'n': 'PayPal', 'v': 'shop@example.com', 'co': 0xFF003087}]}
    ctx = b.new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=3)
    pg = ctx.new_page()
    pg.route('**/firestore.googleapis.com/**', lambda r: r.fulfill(status=200, content_type='application/json',
                                                                   body=json.dumps({'fields': {k: enc(v) for k, v in doc.items()}})))
    pg.route('**/accounts.google.com/**', lambda r: r.abort())
    pg.goto(SITE.as_uri() + '?i=demo1')
    pg.wait_for_timeout(1500)
    pg.screenshot(path=str(out))
    ctx.close()
    return out


def scenes(lang, kind):
    t, w = T[lang], W[lang]
    cust, _ = NAMES[lang]
    raw = MEDIA / lang / 'raw'
    has = lambda s: (raw / f'{s}.png').exists()
    S = []
    S.append({'type': 'title', 'dur': 2.6, 'title': w['app'], 'sub': w['tag']})
    S.append({'type': 'switch', 'dur': 3.6, 'title': w['mm'], 'sub': w['mmsub'], 'on': w['on'], 'shop': SHOP[lang]})
    S.append({'type': 'phone', 'dur': 3.4, 'shot': 'shop', 'title': t['shop'][0], 'sub': t['shop'][1], 'move': 'tiltL'})
    if has('quick'):
        S.append({'type': 'phone', 'dur': 3.6, 'shot': 'quick', 'title': t['quick'][0], 'sub': t['quick'][1], 'move': 'zoomB'})
    if has('link'):
        S.append({'type': 'phone', 'dur': 4.2, 'shot': 'link', 'title': w['link'], 'sub': w['linksub'], 'move': 'tiltR',
                  'notice': w['notice'].format(cust), 'noticeApp': w['noticeApp'], 'now': w['now']})
    S.append({'type': 'phone', 'dur': 3.4, 'shot': 'pays', 'title': t['pays'][0], 'sub': t['pays'][1], 'move': 'zoomT'})
    S.append({'type': 'phone', 'dur': 3.4, 'shot': 'cash', 'title': t['cash'][0], 'sub': t['cash'][1], 'move': 'tiltL'})
    if kind == 'long':
        S.append({'type': 'phone', 'dur': 4.2, 'shot': 'accounts', 'title': t['accounts'][0], 'sub': t['accounts'][1], 'move': 'zoomT'})
        S.append({'type': 'phone', 'dur': 4.2, 'shot': 'statement', 'title': t['statement'][0], 'sub': t['statement'][1], 'move': 'tiltR'})
        S.append({'type': 'phone', 'dur': 4.0, 'shot': 'entry', 'title': t['entry'][0], 'sub': t['entry'][1], 'move': 'zoomB'})
        S.append({'type': 'phone', 'dur': 4.0, 'shot': 'statement', 'title': w['auto'], 'sub': w['autosub'], 'move': 'zoomT',
                  'notice': '💬 ' + w['autosub'], 'noticeApp': 'SMS', 'now': w['now']})
        S.append({'type': 'phone', 'dur': 4.0, 'shot': 'reports', 'title': t['reports'][0], 'sub': t['reports'][1], 'move': 'tiltL'})
        S.append({'type': 'phone', 'dur': 4.0, 'shot': 'reminders', 'title': t['reminders'][0], 'sub': t['reminders'][1], 'move': 'tiltR'})
        S.append({'type': 'wall', 'dur': 4.5, 'shots': [s for s in ['accounts', 'shop', 'cash', 'statement', 'reports'] if has(s)],
                  'title': w['app'], 'sub': w['tag']})
    else:
        S.append({'type': 'phone', 'dur': 3.2, 'shot': 'statement', 'title': t['statement'][0], 'sub': t['statement'][1], 'move': 'tiltR'})
    S.append({'type': 'end', 'dur': 3.0, 'title': w['end'], 'sub': w['endsub'], 'app': w['app']})
    return S


PAGE = r'''<!doctype html><html dir="__DIR__" lang="__LANG__"><head><meta charset="utf-8"><style>
@font-face{font-family:T;src:url(data:font/ttf;base64,__FB__);font-weight:800}
@font-face{font-family:T;src:url(data:font/ttf;base64,__FM__);font-weight:500}
*{box-sizing:border-box}
html,body{margin:0;width:__W__px;height:__H__px;overflow:clip;background:#0E241B}
#v,#bg,#glow{direction:ltr}
.cap,.card{direction:__DIR__}
body{font-family:T,'Noto Sans','Noto Sans Devanagari','Noto Sans Bengali','Noto Sans CJK SC',sans-serif}
#bg{position:absolute;inset:0;background:radial-gradient(110% 60% at 50% 0%,#24563F 0%,#123628 45%,#0B1F17 100%)}
#glow{position:absolute;width:100%;height:60%;left:0;top:30%;background:radial-gradient(closest-side,rgba(226,190,98,.30),transparent);filter:blur(10px)}
.cap{position:absolute;left:6%;right:6%;top:6.2%;text-align:center;color:#fff}
.cap h1{margin:0;font-size:__F1__px;font-weight:800;line-height:1.2;text-shadow:0 4px 20px rgba(0,0,0,.35)}
.cap p{margin:.5em 0 0;font-size:__F2__px;font-weight:500;color:#F0CF78;line-height:1.5}
.stage{position:absolute;left:50%;top:58%;perspective:1800px}
.phone{position:absolute;width:__PW__px;height:__PH__px;left:calc(__PW__px/-2);top:calc(__PH__px/-2);border-radius:__PR__px;background:#111;padding:__PP__px;
 box-shadow:0 60px 120px rgba(0,0,0,.55),0 0 0 3px #C9A24A,inset 0 0 0 2px #333;transform-style:preserve-3d}
.phone .scr{width:100%;height:100%;border-radius:__SR__px;overflow:hidden;position:relative;background:#F4F3F7}
.phone img{width:100%;height:calc(100% - __SB__px);margin-top:__SB__px;object-fit:cover;object-position:top;display:block}
.sbar{position:absolute;top:0;left:0;right:0;height:__SB__px;display:flex;align-items:center;justify-content:space-between;padding:0 11%;direction:ltr;
 font:800 __SBF__px -apple-system,'Noto Sans',sans-serif;color:#111;z-index:2}
.sbar .bt{width:1.9em;height:.95em;border:2px solid #111;border-radius:.3em;position:relative}.sbar .bt::after{content:'';position:absolute;inset:2px;right:25%;background:#111;border-radius:.15em}
.notch{position:absolute;top:__NT__px;left:50%;width:32%;height:__NH__px;margin-left:-16%;background:#000;border-radius:999px;z-index:3}
.notice{position:absolute;left:4%;right:4%;top:__NB__px;z-index:4;background:rgba(245,245,245,.92);backdrop-filter:blur(20px);border-radius:__NR__px;padding:__NP__px;
 display:flex;gap:__NG__px;align-items:center;box-shadow:0 10px 30px rgba(0,0,0,.25);font-size:__NF__px;color:#111}
.notice .ic{width:__NI__px;height:__NI__px;border-radius:22%;background:url(__ICON__) center/cover;flex:none}
.notice .tx{flex:1;min-width:0}.notice .tx b{display:block;font-size:.85em;color:#555}.notice .tx span{font-weight:800}
.card{position:absolute;left:50%;top:56%;width:78%;transform:translate(-50%,-50%);background:#fff;border-radius:__CR__px;padding:__CP__px;box-shadow:0 40px 90px rgba(0,0,0,.45);
 display:flex;align-items:center;gap:__CG__px}
.card .ic{width:__CI__px;height:__CI__px;border-radius:50%;background:rgba(201,162,74,.18);display:flex;align-items:center;justify-content:center;font-size:__CIF__px;flex:none}
.card .tx{flex:1}.card .tx b{display:block;font-size:__CF__px;color:#1B1712}.card .tx span{font-size:__CF2__px;color:#8A7A60}
.sw{width:__SWW__px;height:__SWH__px;border-radius:999px;background:#D8D2C6;position:relative;flex:none;transition:none}
.sw i{position:absolute;top:6%;width:__SWK__px;height:__SWK__px;border-radius:50%;background:#fff;box-shadow:0 3px 8px rgba(0,0,0,.25)}
.tap{position:absolute;width:__TAP__px;height:__TAP__px;border-radius:50%;background:rgba(255,255,255,.55);border:3px solid rgba(255,255,255,.9);pointer-events:none}
.logo{position:absolute;left:50%;top:42%;width:__LG__px;height:__LG__px;margin-left:calc(__LG__px/-2);border-radius:23%;overflow:hidden;
 box-shadow:0 30px 80px rgba(0,0,0,.5),0 0 0 3px #C9A24A;background:url(__ICON__) center/cover}
.wall{position:absolute;inset:0}
.wall .phone{box-shadow:0 30px 60px rgba(0,0,0,.5),0 0 0 2px #C9A24A}
</style></head><body><div id="bg"></div><div id="glow"></div><div id="v"></div>
<script>
const S=__SCENES__, IMG=__IMGS__, W=__W__, H=__H__, RTL=__RTL__;
const v=document.getElementById('v');
const ease=x=>x<0?0:x>1?1:(x<.5?4*x*x*x:1-Math.pow(-2*x+2,3)/2);
const out=x=>x<0?0:x>1?1:1-Math.pow(1-x,3);
const cl=(x,a,b)=>Math.max(a,Math.min(b,x));
let starts=[],tot=0;for(const s of S){starts.push(tot);tot+=s.dur}
window.TOTAL=tot;
function cap(s,p){const a=out(p/0.12), b=1-ease((p-0.9)/0.1);const o=Math.min(a,b);
 return `<div class="cap" style="opacity:${o};transform:translateY(${(1-a)*40}px)"><h1>${s.title}</h1><p>${s.sub||''}</p></div>`}
function phone(src,style,extra){return `<div class="phone" style="${style}"><div class="scr"><div class="sbar"><span>9:41</span><span class="bt"></span></div><div class="notch"></div><img src="${src}">${extra||''}</div></div>`}
function draw(t){
 let i=0;while(i<S.length-1&&t>=starts[i+1])i++;
 const s=S[i],lt=t-starts[i],p=lt/s.dur;let h='';
 const enter=out(lt/0.55), leave=ease((lt-(s.dur-0.45))/0.45);
 const dirX=RTL?-1:1;
 if(s.type==='title'){
  const a=out(lt/0.8);
  h+=`<div class="logo" style="transform:scale(${0.6+0.4*a}) rotate(${(1-a)*-12}deg);opacity:${Math.min(a,1-leave)}"></div>`;
  h+=`<div class="cap" style="top:58%;opacity:${Math.min(out((lt-0.35)/0.6),1-leave)};transform:translateY(${(1-out((lt-0.35)/0.6))*30}px)"><h1>${s.title}</h1><p>${s.sub}</p></div>`;
 } else if(s.type==='switch'){
  h+=cap(s,p);
  const on=ease((lt-1.3)/0.45);
  const cardIn=out(lt/0.5);
  h+=`<div class="card" style="opacity:${Math.min(cardIn,1-leave)};transform:translate(-50%,-50%) scale(${0.9+0.1*cardIn})">
   <div class="ic">🏪</div><div class="tx"><b>${s.title}</b><span>${on>0.5?s.on+' • '+s.shop:''}</span></div>
   <div class="sw" style="background:${on>0.5?'#2E8B63':'#D8D2C6'}"><i style="${RTL?'right':'left'}:${4+on*46}%"></i></div></div>`;
  const tp=cl((lt-0.9)/0.6,0,1);
  if(tp>0&&tp<1){const sz=1-Math.abs(tp-0.5)*1.2;h+=`<div class="tap" style="left:${RTL?'14%':'74%'};top:54.4%;transform:scale(${0.5+sz*0.6});opacity:${1-Math.abs(tp-0.5)*1.6}"></div>`}
 } else if(s.type==='phone'){
  h+=cap(s,p);
  const m=s.move;let rx=0,ry=0,sc=1,ty=0,tx=0;
  const q=ease(p);
  if(m==='tiltL'){ry=(18-22*q)*dirX;rx=6-4*q;sc=0.94+0.06*q}
  else if(m==='tiltR'){ry=(-18+22*q)*dirX;rx=6-4*q;sc=0.94+0.06*q}
  else if(m==='zoomT'){sc=1+0.22*q;ty=0.16*q}
  else if(m==='zoomB'){sc=1+0.2*q;ty=-0.12*q}
  const inY=(1-enter)*H*0.55, outX=leave*W*1.1*dirX*-1, rot=(1-enter)*10;
  let extra='';
  if(s.notice){const np=out((lt-1.4)/0.5);const nl=ease((lt-(s.dur-0.7))/0.4);
   extra=`<div class="notice" style="transform:translateY(${(np-1)*160-nl*160}%);opacity:${np*(1-nl)}"><div class="ic"></div><div class="tx"><b>${s.noticeApp} · ${s.now}</b><span>${s.notice}</span></div></div>`}
  h+=`<div class="stage" style="transform:translate(${outX+tx*W}px,${inY+ty*H}px) scale(${sc}) rotate(${rot}deg)">`+
     phone(IMG[s.shot],`transform:rotateX(${rx}deg) rotateY(${ry}deg)`,extra)+`</div>`;
 } else if(s.type==='wall'){
  h+=cap(s,p);
  const n=s.shots.length;
  h+='<div class="wall">';
  s.shots.forEach((k,j)=>{const off=(j-(n-1)/2);const a=out((lt-j*0.12)/0.6);
   h+=`<div class="stage" style="transform:translate(${off*W*0.27}px,${(1-a)*H*0.5+Math.abs(off)*H*0.035}px) scale(${0.52-Math.abs(off)*0.04})">`+
   phone(IMG[k],`transform:rotateY(${-off*14}deg);opacity:${a}`)+`</div>`});
  h+='</div>';
 } else if(s.type==='end'){
  const a=out(lt/0.7);
  h+=`<div class="logo" style="top:30%;transform:scale(${0.7+0.3*a})"></div>`;
  h+=`<div class="cap" style="top:50%;opacity:${a}"><h1>${s.app}</h1><div style="display:inline-block;margin-top:1.1em;padding:.45em 1.4em;border-radius:999px;background:#C9A24A;color:#1B1712;font-weight:800;font-size:__F2__px;transform:scale(${0.9+0.1*Math.sin(lt*5)})">${s.title}</div><p>${s.sub}</p></div>`;
 }
 const fin=1-ease((t-(tot-0.5))/0.5);
 v.innerHTML=h;v.style.opacity=fin;
}
window.draw=draw;
</script></body></html>'''


def build(b, lang, kind, w, h, out):
    S = scenes(lang, kind)
    imgs = {}
    for s in S:
        for k in ([s['shot']] if 'shot' in s else s.get('shots', [])):
            if k not in imgs:
                imgs[k] = 'data:image/png;base64,' + b64(MEDIA / lang / 'raw' / f'{k}.png')
    pw = w * 0.66
    ph = pw * 2532 / 1170
    f1 = w * 0.072
    rep = {
        '__DIR__': 'rtl' if lang in RTL else 'ltr', '__LANG__': lang, '__W__': str(w), '__H__': str(h),
        '__FB__': b64(ROOT / 'assets/fonts/Tajawal-Bold.ttf'), '__FM__': b64(ROOT / 'assets/fonts/Tajawal-Medium.ttf'),
        '__F1__': f'{f1:.0f}', '__F2__': f'{f1 * 0.5:.0f}', '__PW__': f'{pw:.0f}', '__PH__': f'{ph:.0f}', '__PR__': f'{pw * 0.14:.0f}',
        '__PP__': f'{pw * 0.03:.0f}', '__SR__': f'{pw * 0.115:.0f}', '__NT__': f'{pw * 0.03:.0f}', '__NH__': f'{pw * 0.075:.0f}',
        '__SB__': f'{pw * 0.12:.0f}', '__SBF__': f'{pw * 0.045:.0f}',
        '__NB__': f'{pw * 0.13:.0f}', '__NR__': f'{pw * 0.06:.0f}', '__NP__': f'{pw * 0.035:.0f}', '__NG__': f'{pw * 0.03:.0f}',
        '__NF__': f'{pw * 0.042:.0f}', '__NI__': f'{pw * 0.1:.0f}', '__CR__': f'{w * 0.05:.0f}', '__CP__': f'{w * 0.045:.0f}',
        '__CG__': f'{w * 0.035:.0f}', '__CI__': f'{w * 0.12:.0f}', '__CIF__': f'{w * 0.06:.0f}', '__CF__': f'{w * 0.05:.0f}',
        '__CF2__': f'{w * 0.034:.0f}', '__SWW__': f'{w * 0.16:.0f}', '__SWH__': f'{w * 0.09:.0f}', '__SWK__': f'{w * 0.079:.0f}',
        '__ICON__': 'data:image/png;base64,' + b64(ROOT / 'assets/images/icon.png'),
        '__TAP__': f'{w * 0.1:.0f}', '__LG__': f'{w * 0.3:.0f}', '__LGF__': f'{w * 0.15:.0f}',
        '__SCENES__': json.dumps(S, ensure_ascii=False), '__IMGS__': json.dumps(imgs), '__RTL__': 'true' if lang in RTL else 'false',
    }
    html = PAGE
    for k, val in rep.items():
        html = html.replace(k, val)
    ctx = b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=1)
    pg = ctx.new_page()
    pg.set_content(html, wait_until='load')
    pg.wait_for_timeout(800)
    total = pg.evaluate('TOTAL')
    n = int(total * FPS)
    out.parent.mkdir(parents=True, exist_ok=True)
    ff = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', str(FPS), '-c:v', 'mjpeg', '-i', '-',
                           '-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo', '-shortest',
                           '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-pix_fmt', 'yuv420p', '-r', str(FPS),
                           '-c:a', 'aac', '-b:a', '128k', '-movflags', '+faststart', str(out)], stdin=subprocess.PIPE)
    for i in range(n):
        pg.evaluate(f'draw({i / FPS})')
        ff.stdin.write(pg.screenshot(type='jpeg', quality=92))
    ff.stdin.close()
    ff.wait()
    ctx.close()
    print(lang, kind, f'{w}x{h}', f'{total:.1f}s', out.stat().st_size // 1024, 'KB', flush=True)


def main():
    langs = sys.argv[1].split(',') if len(sys.argv) > 1 and sys.argv[1] else ['ar', 'en', 'ur', 'hi', 'bn', 'zh', 'tr', 'fr', 'id']
    kinds = sys.argv[2].split(',') if len(sys.argv) > 2 else ['short', 'long']
    with sync_playwright() as p:
        b = p.chromium.launch()
        for lang in langs:
            link_picture(b, lang)
            d = MEDIA / lang / 'video'
            if 'short' in kinds:
                build(b, lang, 'short', 886, 1920, d / 'short-apple-886x1920.mp4')
                build(b, lang, 'short', 1080, 1920, d / 'short-1080x1920.mp4')
            if 'long' in kinds:
                build(b, lang, 'long', 1080, 1920, d / 'long-1080x1920.mp4')
        b.close()


if __name__ == '__main__':
    main()
