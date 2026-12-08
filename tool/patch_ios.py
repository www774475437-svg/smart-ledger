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
d['LSApplicationQueriesSchemes'] = ['whatsapp', 'tel', 'sms', 'https']
d['UISupportsDocumentBrowser'] = False
d['LSSupportsOpeningDocumentsInPlace'] = False
p.write_bytes(plistlib.dumps(d))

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
if team:
    s = s.replace('PRODUCT_BUNDLE_IDENTIFIER = %s;' % BID, 'PRODUCT_BUNDLE_IDENTIFIER = %s;\n\t\t\t\tDEVELOPMENT_TEAM = %s;' % (BID, team))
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
print('ios patched', 'team set' if team else 'no team')
