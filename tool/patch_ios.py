"""Prepares the generated iPhone project of «دفتر الحسابات الذكي»: name, permissions, iOS version,
bundle identifier with the team, and the gold icon."""
import json, os, pathlib, plistlib, re
from PIL import Image

BID = 'com.abualathari.smartLedger'
ios = pathlib.Path('ios')
p = ios / 'Runner/Info.plist'
d = plistlib.loads(p.read_bytes())
d['CFBundleDisplayName'] = 'دفتر الحسابات'
d['CFBundleName'] = 'SmartLedger'
d['CFBundleDevelopmentRegion'] = 'ar'
d['CFBundleLocalizations'] = ['ar', 'en', 'ur', 'hi', 'bn', 'zh', 'tr', 'fr', 'id']
d['ITSAppUsesNonExemptEncryption'] = False
d['NSMicrophoneUsageDescription'] = 'يُستخدم الميكروفون حين تكتب القيد بصوتك.'
d['NSSpeechRecognitionUsageDescription'] = 'يُستخدم التعرّف على الصوت ليكتب ما تقوله في القيد.'
d['NSCameraUsageDescription'] = 'تُستخدم الكاميرا لتصوير الإيصال وإرفاقه بالقيد.'
d['NSPhotoLibraryUsageDescription'] = 'تُستخدم صورك حين تختار صورة إيصال لترفقها بالقيد.'
# one of the plugins mentions the location; Apple asks for a sentence even though the ledger never uses it
d['NSLocationWhenInUseUsageDescription'] = 'لا يستخدم دفتر الحسابات موقعك.'
d['NSFaceIDUsageDescription'] = 'يُستخدم بصمة الوجه لقفل دفترك فلا يفتحه غيرك.'
d['LSApplicationQueriesSchemes'] = ['whatsapp', 'tel', 'sms', 'https', 'shortcuts']
d['UISupportsDocumentBrowser'] = False
d['LSSupportsOpeningDocumentsInPlace'] = False
# Google sign-in: the app's own client, and the address Google returns to
IOS_CLIENT = '99904779770-ne47kim2l8hklo3f4v2l0p5enejf7fvi'
d['GIDClientID'] = IOS_CLIENT + '.apps.googleusercontent.com'
d['CFBundleURLTypes'] = [{'CFBundleTypeRole': 'Editor', 'CFBundleURLSchemes': ['com.googleusercontent.apps.' + IOS_CLIENT]},
                         # the shortcut that sends the messages comes back to the book by this address
                         {'CFBundleTypeRole': 'Viewer', 'CFBundleURLName': 'smartledger', 'CFBundleURLSchemes': ['smartledger']}]
# coming back from the shortcut must leave the open page as it is
d['FlutterDeepLinkingEnabled'] = False
p.write_bytes(plistlib.dumps(d))

# Sign in with Apple
(ios / 'Runner/Runner.entitlements').write_text('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.developer.applesignin</key><array><string>Default</string></array>
</dict></plist>
''')

pod = ios / 'Podfile'
if pod.exists():
    s = pod.read_text()
    s = re.sub(r"#?\s*platform :ios, '[\d.]+'", "platform :ios, '15.0'", s, count=1)
    pod.write_text(s)
pbx = ios / 'Runner.xcodeproj/project.pbxproj'
s = pbx.read_text()
s = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.0;', s)
s = s.replace('PRODUCT_BUNDLE_IDENTIFIER = com.abualathari.smartLedger;', 'PRODUCT_BUNDLE_IDENTIFIER = %s;' % BID)
team = os.environ.get('APPLE_TEAM_ID', '')
extra = '\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'
if team:
    extra += '\n\t\t\t\tDEVELOPMENT_TEAM = %s;' % team
# signed while it is built (so the Apple sign-in right is inside), when the profile was fetched first
prof = os.environ.get('PROFILE_NAME', '')
if team and prof and os.environ.get('SIGN_IN_BUILD') == '1':
    extra += '\n\t\t\t\tCODE_SIGN_STYLE = Manual;\n\t\t\t\t"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "Apple Distribution";\n\t\t\t\tPROVISIONING_PROFILE_SPECIFIER = "%s";' % prof
s = s.replace('PRODUCT_BUNDLE_IDENTIFIER = %s;' % BID, 'PRODUCT_BUNDLE_IDENTIFIER = %s;%s' % (BID, extra))
s = re.sub(r'TARGETED_DEVICE_FAMILY = "[\d,]+";', 'TARGETED_DEVICE_FAMILY = "1";', s)
pbx.write_text(s)
fw = ios / 'Flutter/AppFrameworkInfo.plist'
if fw.exists():
    t = fw.read_text()
    t = re.sub(r'(<key>MinimumOSVersion</key>\s*<string>)[0-9.]+(</string>)', r'\g<1>15.0\2', t)
    fw.write_text(t)

# the icon (the App Store allows no transparency)
src = Image.open('assets/images/icon.png').convert('RGBA')
bg = Image.new('RGBA', src.size, (10, 8, 5, 255))
big = Image.alpha_composite(bg, src).convert('RGB').resize((1024, 1024), Image.LANCZOS)
ic = ios / 'Runner/Assets.xcassets/AppIcon.appiconset'
for e in json.loads((ic / 'Contents.json').read_text())['images']:
    if 'filename' not in e:
        continue
    px = round(float(e['size'].split('x')[0]) * int(e['scale'][0]))
    big.resize((px, px), Image.LANCZOS).save(ic / e['filename'])

# the icons a member may choose: an icon set for each, named in the build so Xcode puts them all in
import sys as _sys
_sys.path.insert(0, 'tool')
from make_icon import THEMES, draw
alts = []
for name in THEMES:
    if name == 'gold':
        continue
    d = ios / f'Runner/Assets.xcassets/AppIcon-{name}.appiconset'
    d.mkdir(parents=True, exist_ok=True)
    draw(name).convert('RGB').save(d / 'icon.png')
    (d / 'Contents.json').write_text(json.dumps({'images': [{'filename': 'icon.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'}],
                                                 'info': {'author': 'xcode', 'version': 1}}))
    alts.append(f'AppIcon-{name}')
s = pbx.read_text()
if 'ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES' not in s:
    s = s.replace('ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;',
                  'ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;\n\t\t\t\tASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = "%s";\n\t\t\t\tASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS = YES;' % ' '.join(alts))
    pbx.write_text(s)
print('alternate icons:', s.count('ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES'))

# the channel that changes the icon, kept in the app's own delegate
ad = ios / 'Runner/AppDelegate.swift'
a = ad.read_text()
if 'ledger/icon' not in a:
    m = re.search(r'GeneratedPluginRegistrant\.register\(with: ([^)]+)\)', a)
    reg = m.group(1).strip()
    a = a.replace(m.group(0), m.group(0) + '\n    if let r = %s.registrar(forPlugin: "IconSwitch") { IconSwitch.register(with: r) }' % reg, 1)
    a += '''

/// The member's choice of icon: «gold» is the app's own, the others are its alternate icons.
class IconSwitch: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "ledger/icon", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(IconSwitch(), channel: ch)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "set" else { result(FlutterMethodNotImplemented); return }
    let want = (call.arguments as? String) ?? "gold"
    guard UIApplication.shared.supportsAlternateIcons else { result(false); return }
    DispatchQueue.main.async {
      UIApplication.shared.setAlternateIconName(want == "gold" ? nil : "AppIcon-" + want) { e in result(e == nil) }
    }
  }
}
'''
    ad.write_text(a)
print('AppDelegate:', ad.read_text())
print('ios patched', 'team set' if team else 'no team')
