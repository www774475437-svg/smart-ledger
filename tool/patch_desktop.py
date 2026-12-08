"""Prepares the generated Windows and Mac projects: the name, the window, the permissions and the gold icon."""
import json, pathlib, plistlib, re, sys
from PIL import Image

src = Image.open('assets/images/icon.png').convert('RGBA')

if 'windows' in sys.argv:
    w = pathlib.Path('windows/runner')
    src.save(w / 'resources/app_icon.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    m = w / 'main.cpp'
    s = m.read_text(encoding='utf-8')
    s = re.sub(r'Win32Window::Size size\(\d+, \d+\);', 'Win32Window::Size size(460, 900);', s)
    s = re.sub(r'window\.Create\(L"[^"]*"', 'window.Create(L"Smart Ledger"', s)
    m.write_text(s, encoding='utf-8')
    rc = w / 'Runner.rc'
    t = rc.read_text(encoding='utf-8', errors='ignore')
    t = re.sub(r'VALUE "ProductName", "[^"]*"', 'VALUE "ProductName", "Smart Ledger"', t)
    t = re.sub(r'VALUE "FileDescription", "[^"]*"', 'VALUE "FileDescription", "Smart Ledger"', t)
    rc.write_text(t, encoding='utf-8')
    # the fingerprint plugin still uses the old coroutine headers that the newest Visual Studio refuses
    cm = pathlib.Path('windows/CMakeLists.txt')
    c = cm.read_text(encoding='utf-8')
    if '_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS' not in c:
        c = re.sub(r'(project\([^)]*\)\n)', r'\1add_compile_definitions(_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)\n', c, count=1)
        assert '_SILENCE_EXPERIMENTAL' in c
        cm.write_text(c, encoding='utf-8')
    print('windows patched')

if 'macos' in sys.argv:
    mac = pathlib.Path('macos/Runner')
    for name in ('DebugProfile.entitlements', 'Release.entitlements'):
        p = mac / name
        d = plistlib.loads(p.read_bytes())
        d['com.apple.security.app-sandbox'] = True
        d['com.apple.security.network.client'] = True
        d['com.apple.security.device.audio-input'] = True
        d['com.apple.security.device.camera'] = True
        d['com.apple.security.files.user-selected.read-write'] = True
        p.write_bytes(plistlib.dumps(d))
    p = mac / 'Info.plist'
    d = plistlib.loads(p.read_bytes())
    d['CFBundleDisplayName'] = 'دفتر الحسابات'
    d['NSMicrophoneUsageDescription'] = 'يُستخدم الميكروفون حين تكتب القيد بصوتك.'
    d['NSSpeechRecognitionUsageDescription'] = 'يُستخدم التعرّف على الصوت ليكتب ما تقوله في القيد.'
    d['NSCameraUsageDescription'] = 'تُستخدم الكاميرا لتصوير الإيصال وإرفاقه بالقيد.'
    d['LSApplicationCategoryType'] = 'public.app-category.finance'
    p.write_bytes(plistlib.dumps(d))
    cfg = mac / 'Configs/AppInfo.xcconfig'
    c = cfg.read_text()
    c = re.sub(r'PRODUCT_NAME = .*', 'PRODUCT_NAME = Smart Ledger', c)
    cfg.write_text(c)
    bg = Image.new('RGBA', src.size, (0, 0, 0, 0))
    ic = mac / 'Assets.xcassets/AppIcon.appiconset'
    for e in json.loads((ic / 'Contents.json').read_text())['images']:
        if 'filename' in e:
            px = round(float(e['size'].split('x')[0]) * int(e['scale'][0]))
            src.resize((px, px), Image.LANCZOS).save(ic / e['filename'])
    # the window opens at a phone's width
    mw = mac / 'MainFlutterWindow.swift'
    s = mw.read_text()
    if 'setContentSize' not in s:
        s = s.replace('self.contentViewController = flutterViewController',
                      'self.contentViewController = flutterViewController\n    self.setContentSize(NSSize(width: 460, height: 900))\n    self.center()')
        mw.write_text(s)
    print('macos patched')
