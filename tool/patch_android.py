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
    # the reminders' package is built against Android 37; the app keeps its own target
    s = re.sub(r'compileSdk\s*=\s*flutter\.compileSdkVersion', 'compileSdk = 37', s)
    # the release check of the libraries is not needed here and can crash on some plugins
    if 'checkReleaseBuilds' not in s:
        s = re.sub(r'^(\s*)defaultConfig\s*\{', r'\1lint {\n\1    checkReleaseBuilds = false\n\1    abortOnError = false\n\1}\n\n\1defaultConfig {', s, count=1, flags=re.M)
    # the phone's own reminders (flutter_local_notifications) need the newer Java library
    if 'isCoreLibraryDesugaringEnabled' not in s:
        s = re.sub(r'compileOptions\s*\{', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', s, count=1)
        s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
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
    s = re.sub(r'compileSdkVersion\s+flutter\.compileSdkVersion', 'compileSdkVersion 37', s)
    s = re.sub(r'compileSdk\s*=\s*flutter\.compileSdkVersion', 'compileSdk = 37', s)
    if 'checkReleaseBuilds' not in s:
        s = re.sub(r'^(\s*)defaultConfig\s*\{', r'\1lintOptions {\n\1    checkReleaseBuilds false\n\1    abortOnError false\n\1}\n\n\1defaultConfig {', s, count=1, flags=re.M)
    if 'coreLibraryDesugaringEnabled' not in s:
        s = re.sub(r'compileOptions\s*\{', 'compileOptions {\n        coreLibraryDesugaringEnabled true', s, count=1)
        s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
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
# reminders that ring on their day, and again after the phone restarts
if 'ScheduledNotificationReceiver' not in m:
    m = re.sub(r'(<manifest[^>]*>)', r'\1\n    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>\n'
               r'    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>', m, count=1)
    m = m.replace('</application>',
                  '    <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />\n'
                  '        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">\n'
                  '            <intent-filter>\n'
                  '                <action android:name="android.intent.action.BOOT_COMPLETED"/>\n'
                  '                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>\n'
                  '                <action android:name="android.intent.action.QUICKBOOT_POWERON" />\n'
                  '                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>\n'
                  '            </intent-filter>\n'
                  '        </receiver>\n    </application>', 1)
man.write_text(m)

# the fingerprint lock needs the app's screen to be a FragmentActivity
for f in app.glob('src/main/kotlin/**/MainActivity.kt'):
    t = f.read_text()
    t = t.replace('import io.flutter.embedding.android.FlutterActivity', 'import io.flutter.embedding.android.FlutterFragmentActivity')
    t = t.replace(': FlutterActivity()', ': FlutterFragmentActivity()')
    f.write_text(t)
    print('MainActivity:', t)

# the speech engine is reached only by name: the code shrinker must leave it whole
# Keep rules for release shrinking. WorkManager (used by the home-screen widget) finds its
# Room database by name; without these the app stopped at start on some phones.
(app / 'proguard-rules.pro').write_text(
    '-keep class com.k2fsa.sherpa.onnx.** { *; }\n'
    '-keep class androidx.work.** { *; }\n'
    '-keep class * extends androidx.room.RoomDatabase { *; }\n'
    '-keep class **_Impl { *; }\n'
    '-dontwarn androidx.work.**\n')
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


# the icons a member may choose: each a launcher alias of the one screen; the app turns one on and the others off
import sys as _sys
_sys.path.insert(0, 'tool')
from make_icon import THEMES, draw
for name in THEMES:
    if name == 'gold':
        continue
    big = draw(name).convert('RGBA')
    for d, n in sizes.items():
        big.resize((n, n), Image.LANCZOS).save(app / f'src/main/res/mipmap-{d}/ic_launcher_{name}.png')
m = man.read_text()
if 'activity-alias' not in m:
    # the launcher entry moves from the screen to the aliases
    m = re.sub(r'\s*<intent-filter>\s*<action android:name="android.intent.action.MAIN"\s*/>\s*<category android:name="android.intent.category.LAUNCHER"\s*/>\s*</intent-filter>', '', m, count=1)
    al = ''
    for name in THEMES:
        icon = '@mipmap/ic_launcher' if name == 'gold' else f'@mipmap/ic_launcher_{name}'
        al += (f'\n        <activity-alias android:name=".Icon{name.capitalize()}" android:targetActivity=".MainActivity" '
               f'android:enabled="{"true" if name == "gold" else "false"}" android:exported="true" android:icon="{icon}" android:label="دفتر الحسابات">'
               '\n            <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>'
               '\n        </activity-alias>')
    m = m.replace('</application>', al + '\n    </application>', 1)
    man.write_text(m)
names = ', '.join(f'"{n}"' for n in THEMES)
for f in app.glob('src/main/kotlin/**/MainActivity.kt'):
    pkg = re.search(r'^package .*$', f.read_text(), re.M).group(0)
    f.write_text(pkg + """

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // the member's choice of icon: one launcher alias on, the others off
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ledger/icon").setMethodCallHandler { call, result ->
            when (call.method) {
                "set" -> {
                    val want = (call.arguments as? String) ?: "gold"
                    try {
                        for (n in listOf(""" + names + """)) {
                            val cn = ComponentName(this, packageName + ".Icon" + n.replaceFirstChar { it.uppercase() })
                            packageManager.setComponentEnabledSetting(cn,
                                if (n == want) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                                PackageManager.DONT_KILL_APP)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
""")
    print('MainActivity with icons:', f)
print('android icons ready')


# ---------------- home-screen widgets ----------------
import shutil
res = app / 'src/main/res'
for sub in ('drawable', 'layout', 'xml'):
    (res / sub).mkdir(parents=True, exist_ok=True)
for f in app.glob('src/main/kotlin/**/MainActivity.kt'):
    pkg = re.search(r'^package (.*)$', f.read_text(), re.M).group(1).strip()
    (f.parent / 'LedgerWidgets.kt').write_text(pathlib.Path('tool/widgets/LedgerWidgets.kt').read_text().replace('package PKG', 'package ' + pkg))
    print('widgets in', pkg)
(res / 'drawable/lw_bg.xml').write_text("""<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient android:angle="315" android:startColor="#0F271D" android:endColor="#1E5546"/>
    <corners android:radius="24dp"/>
</shape>
""")
(res / 'drawable/lw_cell.xml').write_text("""<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#1FFFFFFF"/>
    <corners android:radius="14dp"/>
</shape>
""")
HEAD = """<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/w_root" android:layout_width="match_parent" android:layout_height="match_parent"
    android:orientation="vertical" android:padding="14dp" android:layoutDirection="locale" android:background="@drawable/lw_bg">
    <TextView android:id="@+id/w_title" android:layout_width="match_parent" android:layout_height="wrap_content"
        android:textColor="#F0CF78" android:textSize="12sp" android:textStyle="bold" android:maxLines="1" android:textAlignment="viewStart"/>
"""
def cell(lid, vid, color):
    return f"""        <LinearLayout android:layout_width="0dp" android:layout_height="match_parent" android:layout_weight="1"
            android:orientation="vertical" android:gravity="center" android:layout_margin="3dp" android:background="@drawable/lw_cell">
            <TextView android:id="@+id/{lid}" android:layout_width="wrap_content" android:layout_height="wrap_content"
                android:textColor="#CCFFFFFF" android:textSize="11sp" android:maxLines="1"/>
            <TextView android:id="@+id/{vid}" android:layout_width="wrap_content" android:layout_height="wrap_content"
                android:textColor="{color}" android:textSize="18sp" android:textStyle="bold" android:maxLines="1"/>
        </LinearLayout>
"""
(res / 'layout/lw_balance.xml').write_text(HEAD + """    <LinearLayout android:layout_width="match_parent" android:layout_height="0dp" android:layout_weight="1"
        android:orientation="horizontal" android:paddingTop="6dp">
""" + cell('w_a_label', 'w_a', '#7CE3A0') + cell('w_b_label', 'w_b', '#FF8A80') + """    </LinearLayout>
    <TextView android:id="@+id/w_sub" android:layout_width="match_parent" android:layout_height="wrap_content"
        android:textColor="#CCFFFFFF" android:textSize="11sp" android:maxLines="1" android:paddingTop="4dp" android:gravity="center"/>
</LinearLayout>
""")
(res / 'layout/lw_box.xml').write_text(HEAD + """    <TextView android:id="@+id/w_main" android:layout_width="match_parent" android:layout_height="0dp" android:layout_weight="1"
        android:gravity="center_vertical" android:textColor="#FFFFFF" android:textSize="24sp" android:textStyle="bold"
        android:maxLines="1" android:textAlignment="viewStart"/>
    <TextView android:id="@+id/w_sub" android:layout_width="match_parent" android:layout_height="wrap_content"
        android:textColor="#CCFFFFFF" android:textSize="11sp" android:maxLines="2" android:textAlignment="viewStart"/>
</LinearLayout>
""")
rows = ''
for i in range(3):
    rows += f"""    <LinearLayout android:id="@+id/r{i}" android:layout_width="match_parent" android:layout_height="wrap_content"
        android:orientation="horizontal" android:paddingTop="7dp" android:paddingBottom="2dp">
        <TextView android:id="@+id/r{i}n" android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1"
            android:textColor="#FFFFFF" android:textSize="14sp" android:textStyle="bold" android:maxLines="1" android:ellipsize="end" android:textAlignment="viewStart"/>
        <TextView android:id="@+id/r{i}a" android:layout_width="wrap_content" android:layout_height="wrap_content"
            android:textColor="#FFFFFF" android:textSize="12sp" android:maxLines="1"/>
    </LinearLayout>
"""
(res / 'layout/lw_list.xml').write_text(HEAD + rows + """    <TextView android:id="@+id/w_empty" android:layout_width="match_parent" android:layout_height="match_parent"
        android:gravity="center" android:textColor="#CCFFFFFF" android:textSize="13sp" android:visibility="gone"/>
</LinearLayout>
""")
WIDGETS = [('BalanceWidget', 'lw_balance', 'ما لك وما عليك', 180, 110), ('BoxWidget', 'lw_box', 'الصندوق', 180, 110),
           ('DuesWidget', 'lw_list', 'المستحقات القادمة', 250, 110), ('TopWidget', 'lw_list', 'أكبر الديون', 250, 110)]
recv = ''
for name, layout, label, w, h in WIDGETS:
    (res / f'xml/lw_{name.lower()}.xml').write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="{w}dp" android:minHeight="{h}dp" android:updatePeriodMillis="3600000"
    android:initialLayout="@layout/{layout}" android:resizeMode="horizontal|vertical"
    android:widgetCategory="home_screen"/>
""")
    recv += (f'        <receiver android:name=".{name}" android:exported="true" android:label="{label}">\n'
             '            <intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE"/></intent-filter>\n'
             f'            <meta-data android:name="android.appwidget.provider" android:resource="@xml/lw_{name.lower()}"/>\n'
             '        </receiver>\n')
m = man.read_text()
if '.BalanceWidget' not in m:
    m = m.replace('</application>', recv + '    </application>', 1)
    man.write_text(m)
print('android widgets ready')
