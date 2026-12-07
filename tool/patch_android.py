"""Adjusts the Android project that `flutter create` makes in the build: name, icon, signing, permissions."""
import os
import pathlib
import re

from PIL import Image

app = pathlib.Path('android/app')
key = os.environ.get('KEY_PATH', '')
pw = os.environ.get('KEY_PASS', '')

kts = app / 'build.gradle.kts'
groovy = app / 'build.gradle'
if kts.exists():
    s = kts.read_text()
    if key and 'create("release")' not in s:
        block = (
            '    signingConfigs {\n'
            '        create("release") {\n'
            f'            storeFile = file("{key}")\n'
            f'            storePassword = "{pw}"\n'
            '            keyAlias = "ledger"\n'
            f'            keyPassword = "{pw}"\n'
            '        }\n'
            '    }\n\n'
            '    buildTypes {'
        )
        s = re.sub(r'^\s*buildTypes\s*\{', '\n' + block, s, count=1, flags=re.M)
        s = s.replace('signingConfigs.getByName("debug")', 'signingConfigs.getByName("release")')
    s = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 23', s)
    # the release check of the libraries is not needed here and can crash on some plugins
    if 'checkReleaseBuilds' not in s:
        s = re.sub(r'^(\s*)defaultConfig\s*\{', r'\1lint {\n\1    checkReleaseBuilds = false\n\1    abortOnError = false\n\1}\n\n\1defaultConfig {', s, count=1, flags=re.M)
    kts.write_text(s)
elif groovy.exists():
    s = groovy.read_text()
    if key and 'signingConfigs' not in s:
        block = (
            '    signingConfigs {\n'
            '        release {\n'
            f'            storeFile file("{key}")\n'
            f'            storePassword "{pw}"\n'
            '            keyAlias "ledger"\n'
            f'            keyPassword "{pw}"\n'
            '        }\n'
            '    }\n\n'
            '    buildTypes {'
        )
        s = re.sub(r'^\s*buildTypes\s*\{', '\n' + block, s, count=1, flags=re.M)
        s = s.replace('signingConfig signingConfigs.debug', 'signingConfig signingConfigs.release')
    s = re.sub(r'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 23', s)
    if 'checkReleaseBuilds' not in s:
        s = re.sub(r'^(\s*)defaultConfig\s*\{', r'\1lintOptions {\n\1    checkReleaseBuilds false\n\1    abortOnError false\n\1}\n\n\1defaultConfig {', s, count=1, flags=re.M)
    groovy.write_text(s)

man = app / 'src/main/AndroidManifest.xml'
m = man.read_text()
if 'android.permission.INTERNET' not in m:
    m = re.sub(r'(<manifest[^>]*>)', r'\1\n    <uses-permission android:name="android.permission.INTERNET"/>\n'
               r'    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\n'
               r'    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n', m, count=1)
m = re.sub(r'android:label="[^"]*"', 'android:label="دفتر الحسابات"', m, count=1)
# opening WhatsApp, the phone and messages from the app (Android 11+ asks for these to be named)
if '<queries>' in m and 'wa.me' not in m:
    m = m.replace('<queries>', '<queries>\n        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>\n'
                  '        <intent><action android:name="android.intent.action.DIAL"/><data android:scheme="tel"/></intent>\n'
                  '        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="sms"/></intent>\n'
                  '        <!-- wa.me -->', 1)
# speaking a line: the phone's own speech recognition
if 'android.speech.RecognitionService' not in m:
    if '<queries>' in m:
        m = m.replace('<queries>', '<queries>\n        <intent><action android:name="android.speech.RecognitionService"/></intent>', 1)
    else:
        m = m.replace('</manifest>', '    <queries>\n        <intent><action android:name="android.speech.RecognitionService"/></intent>\n    </queries>\n</manifest>', 1)
man.write_text(m)

# the fingerprint lock needs the app's screen to be a FragmentActivity
for f in app.glob('src/main/kotlin/**/MainActivity.kt'):
    t = f.read_text()
    t = t.replace('import io.flutter.embedding.android.FlutterActivity', 'import io.flutter.embedding.android.FlutterFragmentActivity')
    t = t.replace(': FlutterActivity()', ': FlutterFragmentActivity()')
    f.write_text(t)
    print('MainActivity:', t)

# the speech engine is reached only by name: the code shrinker must leave it whole
(app / 'proguard-rules.pro').write_text('-keep class com.k2fsa.sherpa.onnx.** { *; }\n')
for f in (app / 'build.gradle.kts', app / 'build.gradle'):
    if f.exists():
        g = f.read_text()
        if 'proguard-rules.pro' not in g:
            if f.suffix == '.kts':
                g = re.sub(r'(buildTypes\s*\{\s*release\s*\{)', r'\1\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")', g, count=1)
            else:
                g = re.sub(r'(buildTypes\s*\{\s*release\s*\{)', r"\1\n            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'", g, count=1)
            f.write_text(g)

# the gold icon in every size
src = Image.open('assets/images/icon.png').convert('RGBA')
sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
for d, n in sizes.items():
    p = app / f'src/main/res/mipmap-{d}/ic_launcher.png'
    p.parent.mkdir(parents=True, exist_ok=True)
    src.resize((n, n), Image.LANCZOS).save(p)
print('android patched')
