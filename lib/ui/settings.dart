import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/export.dart';
import '../services/rates.dart';
import 'kit.dart';
import 'sign_in.dart';
import 'plus_screen.dart';
import 'perks_ui.dart';
import '../services/perks.dart';
import '../services/plus.dart';
import 'dev_panel.dart';
import 'lock.dart';
import 'rates_screen.dart';
import 'statement.dart';
import 'voice_setup.dart';
import 'welcome.dart';
import '../services/whisper.dart';
import '../services/drive.dart';
import '../services/cloud.dart';
import '../services/account.dart' as acct;

const kVersion = String.fromEnvironment('BUILD', defaultValue: 'dev');

/// «الإعدادات»: the look, the currencies and groups, the name on the statements, the backup, and about.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _restore(BuildContext context) async {
    final l = Ledger.I;
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      final bytes = r?.files.single.bytes;
      if (bytes == null) return;
      final text = utf8.decode(bytes, allowMalformed: true);
      if (!context.mounted) return;
      final how = await showGlassMenuFrom<String>(context, [
        MenuItem('replace', tr('استبدال كل ما في الدفتر بالنسخة'), Icons.restore_rounded),
        MenuItem('merge', tr('إضافة ما ليس عندي فقط'), Icons.merge_rounded),
      ]);
      if (how == null || !context.mounted) return;
      if (how == 'replace') {
        final ok = await confirm(context, tr('استرجاع النسخة'), tr('سيُستبدل كل ما في الدفتر الآن بما في النسخة.'), yes: tr('استرجع'), danger: true);
        if (!ok) return;
      }
      final done = l.restore(text, replace: how == 'replace');
      if (done) {
        try {
          final j = jsonDecode(text) as Map<String, dynamic>;
          if (j['photos'] is Map) await Photos.restore((j['photos'] as Map).cast<String, dynamic>());
        } catch (_) {}
      }
      if (context.mounted) toast(context, done ? tr('تم الاسترجاع: {0} حساب و{1} قيد', [l.accounts.length, l.entries.length]) : tr('هذا الملف ليس نسخة من الدفتر'), bad: !done);
    } catch (_) {
      if (context.mounted) toast(context, tr('تعذّر فتح الملف'), bad: true);
    }
  }

  Future<void> _currencies(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _CurrenciesScreen()));

  Future<void> _snapshots(BuildContext context) async {
    final l = Ledger.I;
    final list = await l.snapshots();
    if (!context.mounted) return;
    if (list.isEmpty) {
      toast(context, tr('لا توجد نسخ تلقائية بعد، تُحفظ أول نسخة غدًا'), bad: true);
      return;
    }
    final key = await showGlassMenuFrom<String>(context, [
      for (final x in list) MenuItem(x.$1, tr('{0} • {1} قيد', [dateText(x.$2), x.$3]), CupertinoIcons.clock),
    ]);
    if (key == null || !context.mounted) return;
    final ok = await confirm(context, tr('الرجوع إلى نسخة سابقة'), tr('يُستبدل الدفتر الآن بما كان عليه في ذلك اليوم.'), yes: tr('ارجع إليها'), danger: true);
    if (!ok) return;
    final done = await l.restoreSnapshot(key);
    if (context.mounted) toast(context, done ? tr('رجع الدفتر إلى تلك النسخة') : tr('تعذّر الرجوع إليها'), bad: !done);
  }

  Future<void> _language(BuildContext context) async {
    final l = Ledger.I;
    final v = await showGlassMenuFrom<String>(context, [for (final x in kLangs) MenuItem(x.$1, x.$2, x.$1 == l.lang ? CupertinoIcons.checkmark_alt : null)]);
    if (v == null) return;
    l.setLang(v);
    l.savePrefs();
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: l,
          builder: (context, _) {
            final days = l.lastBackup == 0 ? -1 : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(l.lastBackup)).inDays;
            return ListView(
              padding: EdgeInsets.only(bottom: barRoom(context)),
              children: [
                PageHead(title: tr('الإعدادات')),
                // the membership first, the full width
                const PlusCard(),
                // the app's own card: the gold mark and its name (in gold all round for a member)
                ListenableBuilder(
                  listenable: Plus.I,
                  builder: (context, _) {
                    final gold = Plus.I.subscribed;
                    return Padding(
                      padding: EdgeInsets.fromLTRB(16, 6, 16, 6),
                      child: Container(
                        padding: EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(24),
                          border: gold ? Border.all(color: kGold, width: 1.4) : null,
                        ),
                        child: Row(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.asset(Perks.I.icon == 'gold' ? 'assets/images/icon.png' : 'assets/images/icons/${Perks.I.icon}.png', width: 60, height: 60),
                          ),
                          SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(tr('دفتر الحسابات الذكي'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text('${l.accounts.length} • ${l.entries.length}', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
                            ]),
                          ),
                          if (gold)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: const LinearGradient(colors: [Color(0xFFE9CD7E), kGoldDeep])),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(CupertinoIcons.checkmark_seal_fill, size: 14, color: Colors.white),
                                const SizedBox(width: 4),
                                Text(tr('عضو'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
                              ]),
                            ),
                        ]),
                      ),
                    );
                  },
                ),
                const AccountCard(),
                // what members get, open to see for everyone
                ListenableBuilder(
                  listenable: Listenable.merge([Plus.I, Perks.I]),
                  builder: (context, _) => GroupCard(title: tr('ميزات العضوية'), children: [
                    GroupTile(
                      icon: CupertinoIcons.doc_richtext,
                      color: kGoldDeep,
                      title: tr('نماذج الكشوف وشعار محلّك'),
                      subtitle: Plus.I.member ? tr('نموذج كشوفك: {0}', [tr(Perks.I.current.name)]) : tr('ثمانية نماذج، وصمّم نموذجك'),
                      trailing: _more(context),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StylesScreen())),
                    ),
                    if (Perks.iconsOffered)
                      GroupTile(
                        icon: CupertinoIcons.app_badge,
                        color: kGoldDeep,
                        title: tr('أيقونة التطبيق'),
                        subtitle: Perks.iconName(Perks.I.icon),
                        trailing: _more(context),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IconsScreen())),
                      ),
                    GroupTile(
                      icon: CupertinoIcons.paperplane_fill,
                      color: kGoldDeep,
                      title: tr('الإرسال التلقائي'),
                      subtitle: tr('رسالة لزبونك عند كل قيد، وتذكير إذا تأخر'),
                      trailing: _more(context),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AutoSendScreen())),
                    ),
                  ]),
                ),
                GroupCard(title: tr('المظهر'), children: [
                  Padding(
                    padding: EdgeInsets.all(12),
                    child: LensTabs(
                      items: [tr('حسب الجهاز'), tr('فاتح'), tr('ليلي')],
                      selected: l.themeMode,
                      onChanged: (i) {
                        l.themeMode = i;
                        l.savePrefs();
                      },
                    ),
                  ),
                  Builder(
                    builder: (bc) => GroupTile(
                      icon: CupertinoIcons.globe,
                      title: tr('اللغة'),
                      trailing: Text(kLangs.firstWhere((x) => x.$1 == l.lang, orElse: () => kLangs.first).$2,
                          style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
                      onTap: () => _language(bc),
                    ),
                  ),
                ]),
                GroupCard(title: tr('الدفتر'), children: [
                  GroupTile(
                    icon: CupertinoIcons.money_dollar_circle,
                    title: tr('العملات'),
                    subtitle: '${l.currencies.map(curName).join(tr('، '))} • ${curName(l.defaultCur)}',
                    onTap: () => _currencies(context),
                  ),
                  GroupTile(icon: CupertinoIcons.folder, title: tr('المجموعات'), subtitle: l.groups.map((g) => g.name).join(tr('، ')), onTap: () => manageGroups(context)),
                  GroupTile(
                    icon: CupertinoIcons.signature,
                    title: tr('اسمك في الكشوف'),
                    subtitle: l.ownerName.isEmpty ? tr('يُكتب أسفل كل كشف PDF') : l.ownerName,
                    onTap: () async {
                      final n = await askText(context, tr('اسمك في الكشوف'), initial: l.ownerName, hint: tr('مثل: الزوقري'));
                      if (n != null) {
                        l.ownerName = n;
                        l.savePrefs();
                      }
                    },
                  ),
                  GroupTile(
                    icon: CupertinoIcons.lightbulb,
                    title: tr('ملاحظات الدفتر الذكية'),
                    subtitle: tr('أكبر المبالغ، والحسابات الساكنة، وتجاوز السقف'),
                    trailing: Switch(
                      value: l.showInsights,
                      onChanged: (v) {
                        l.showInsights = v;
                        l.savePrefs();
                      },
                    ),
                  ),
                  GroupTile(
                    icon: CupertinoIcons.eye_slash,
                    title: tr('إخفاء الحسابات الخالصة'),
                    trailing: Switch(
                      value: l.hideZero,
                      onChanged: (v) {
                        l.hideZero = v;
                        l.savePrefs();
                      },
                    ),
                  ),
                ]),
                if (Whisper.supported)
                  FutureBuilder<String?>(
                    future: Whisper.I.installedKind(),
                    builder: (context, snap) {
                      final k = snap.data;
                      return GroupCard(title: tr('الصوت'), children: [
                        GroupTile(
                          icon: CupertinoIcons.waveform,
                          color: kGoldDeep,
                          title: tr('التعرّف على صوتك'),
                          subtitle: l.voiceMode == 'whisper' && k != null
                              ? tr('التعرّف القوي بلا إنترنت ({0})', [k == 'small' ? tr('الكامل') : tr('الخفيف')])
                              : tr('صوت الجوال'),
                          onTap: () => askVoiceMode(context),
                        ),
                        if (k != null)
                          GroupTile(
                            icon: CupertinoIcons.trash,
                            color: kRed,
                            title: tr('حذف ملف التعرّف القوي'),
                            subtitle: tr('يُفرغ {0} ميغا من الجوال', [Whisper.sizeMb[k]]),
                            onTap: () async {
                              final ok = await confirm(context, tr('حذف ملف الصوت'), tr('يرجع التطبيق إلى صوت الجوال، ويمكنك تنزيله مرة أخرى متى شئت.'), yes: tr('احذف'), danger: true);
                              if (!ok) return;
                              await Whisper.I.remove(k);
                              l.voiceMode = 'system';
                              l.savePrefs();
                            },
                          ),
                      ]);
                    },
                  ),
                GroupCard(title: tr('سعر صرف اليوم'), children: [
                  GroupTile(
                    icon: CupertinoIcons.arrow_2_circlepath,
                    title: tr('سعر صرف اليوم'),
                    subtitle: tr('الأسعار وحاسبة التحويل بين العملات'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RatesScreen())),
                  ),
                  GroupTile(
                    icon: CupertinoIcons.sum,
                    title: tr('المجموع بعملة واحدة'),
                    subtitle: l.showIn == null ? tr('يظهر تحت المجاميع في صفحة الحسابات') : tr('بـ{0}', [l.showIn]),
                    trailing: Switch(
                      value: l.showIn != null,
                      onChanged: (v) {
                        l.showIn = v ? l.defaultCur : null;
                        l.savePrefs();
                        if (v) Rates.I.refresh();
                      },
                    ),
                  ),
                ]),
                FutureBuilder<bool>(
                  future: Lock.available(),
                  builder: (context, snap) => snap.data != true
                      ? SizedBox.shrink()
                      : GroupCard(title: tr('الأمان'), children: [
                          GroupTile(
                            icon: CupertinoIcons.lock_shield,
                            title: tr('قفل بالبصمة'),
                            subtitle: tr('لا يُفتح الدفتر إلا ببصمتك أو وجهك'),
                            trailing: Switch(
                              value: l.lockOn,
                              onChanged: (v) async {
                                // he proves it is him before the lock is turned on or off
                                final ok = await Lock.ask();
                                if (!ok) return;
                                l.lockOn = v;
                                l.savePrefs();
                              },
                            ),
                          ),
                        ]),
                ),
                GroupCard(title: tr('النسخ الاحتياطي'), children: [
                  if (acct.Account.needed && acct.Account.I.complete)
                    ListenableBuilder(
                      listenable: Cloud.I,
                      builder: (context, _) => GroupTile(
                        icon: CupertinoIcons.checkmark_shield_fill,
                        color: kGreen,
                        title: tr('دفترك محفوظ في حسابك'),
                        subtitle: Cloud.I.last == 0
                            ? tr('يُحفظ وحده بعد كل تغيير، ويرجع حين تدخل بحسابك من أي جوال')
                            : tr('آخر حفظ {0} {1}', [dateText(DateTime.fromMillisecondsSinceEpoch(Cloud.I.last)), timeText(DateTime.fromMillisecondsSinceEpoch(Cloud.I.last))]),
                        trailing: Cloud.I.busy
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
                            : Builder(
                                builder: (bc) => IconButton(
                                  icon: const Icon(Icons.more_horiz_rounded),
                                  onPressed: () async {
                                    final v = await showGlassMenuFrom<String>(bc, [
                                      MenuItem('now', tr('احفظ الآن'), CupertinoIcons.cloud_upload),
                                      MenuItem('back', tr('استرجاع من حسابك'), CupertinoIcons.cloud_download),
                                    ]);
                                    if (v == 'now') {
                                      await Cloud.I.push();
                                      if (context.mounted) toast(context, tr('حُفظ دفترك في حسابك'));
                                    } else if (v == 'back' && context.mounted) {
                                      final ok = await confirm(context, tr('استرجاع من حسابك'), tr('سيُستبدل كل ما في الدفتر الآن بما حُفظ في حسابك.'), yes: tr('استرجع'), danger: true);
                                      if (!ok) return;
                                      final done = await Cloud.I.pull();
                                      if (context.mounted) toast(context, done ? tr('رجع دفترك من حسابك') : tr('لا يوجد دفتر محفوظ في حسابك'), bad: !done);
                                    }
                                  },
                                ),
                              ),
                      ),
                    ),
                  GroupTile(
                    icon: CupertinoIcons.cloud_upload,
                    color: kGreen,
                    title: tr('حفظ نسخة احتياطية'),
                    subtitle: days < 0 ? tr('لم تحفظ نسخة بعد، احفظها في الملفات أو جوجل درايف') : (days == 0 ? tr('آخر نسخة اليوم') : tr('آخر نسخة قبل {0} يوم', [days])),
                    titleColor: days < 0 || days > 14 ? kRed : null,
                    onTap: () => shareBackup(),
                  ),
                  GroupTile(icon: CupertinoIcons.arrow_counterclockwise, title: tr('استرجاع نسخة'), subtitle: tr('من ملف نسخة حفظته من قبل'), onTap: () => _restore(context)),
                  if (Drive.offered)
                    ListenableBuilder(
                      listenable: Drive.I..load(),
                      builder: (context, _) {
                        final d = Drive.I;
                        return Column(children: [
                          GroupTile(
                            icon: CupertinoIcons.cloud,
                            color: const Color(0xFF1E8E3E),
                            title: tr('نسخة يومية في Google Drive'),
                            subtitle: !d.on
                                ? tr('تُحفظ نسخة من دفترك في حسابك على Google Drive كل يوم')
                                : (d.last == 0 ? d.email : tr('آخر نسخة {0} • {1}', [dateText(DateTime.fromMillisecondsSinceEpoch(d.last)), d.email])),
                            trailing: d.busy
                                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
                                : Switch(
                                    value: d.on,
                                    onChanged: (v) async {
                                      final e = await d.turn(v);
                                      if (context.mounted && v) toast(context, e == null ? tr('حُفظت أول نسخة في Google Drive') : tr('لم يكتمل الربط بـ Google Drive'), bad: e != null);
                                    },
                                  ),
                          ),
                          if (d.on)
                            GroupTile(
                              icon: CupertinoIcons.cloud_download,
                              title: tr('استرجاع من Google Drive'),
                              subtitle: tr('آخر نسخة حُفظت هناك'),
                              onTap: () async {
                                final ok = await confirm(context, tr('استرجاع النسخة'), tr('سيُستبدل كل ما في الدفتر الآن بما في النسخة.'), yes: tr('استرجع'), danger: true);
                                if (!ok) return;
                                final text = await d.fetch();
                                if (text == null) {
                                  if (context.mounted) toast(context, tr('لا توجد نسخة في Google Drive'), bad: true);
                                  return;
                                }
                                final done = l.restore(text, replace: true);
                                if (done) {
                                  try {
                                    final j = jsonDecode(text) as Map<String, dynamic>;
                                    if (j['photos'] is Map) await Photos.restore((j['photos'] as Map).cast<String, dynamic>());
                                  } catch (_) {}
                                }
                                if (context.mounted) toast(context, done ? tr('تم الاسترجاع: {0} حساب و{1} قيد', [l.accounts.length, l.entries.length]) : tr('هذا الملف ليس نسخة من الدفتر'), bad: !done);
                              },
                            ),
                        ]);
                      },
                    ),
                  GroupTile(
                    icon: CupertinoIcons.clock,
                    title: tr('النسخ التلقائية'),
                    subtitle: tr('نسخة كل يوم على الجوال، وتبقى آخر 7 أيام'),
                    trailing: Switch(
                      value: l.autoBackup,
                      onChanged: (v) {
                        l.autoBackup = v;
                        l.savePrefs();
                      },
                    ),
                  ),
                  Builder(
                    builder: (bc) => GroupTile(
                      icon: CupertinoIcons.time,
                      title: tr('الرجوع إلى يوم سابق'),
                      subtitle: tr('من النسخ التلقائية'),
                      onTap: () => _snapshots(bc),
                    ),
                  ),
                ]),
                GroupCard(title: tr('عن التطبيق'), children: [
                  GroupTile(icon: CupertinoIcons.book, title: tr('شرح التطبيق'), onTap: () => showWelcome(context)),
                  GroupTile(icon: CupertinoIcons.info, title: tr('الإصدار'), onTap: () => versionTapped(context), trailing: Text('1.0.$kVersion', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700))),
                ]),
                // the developer's name, small, under the version
                Padding(
                  padding: EdgeInsets.only(top: 2, bottom: 6),
                  child: Text(tr('أبو عبد الرحمن أحمد الأثري'), textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: mutedOf(context).withValues(alpha: 0.7))),
                ),
                GroupCard(children: [
                  GroupTile(
                    icon: CupertinoIcons.trash,
                    color: kRed,
                    title: tr('مسح كل البيانات'),
                    titleColor: kRed,
                    onTap: () async {
                      final ok = await confirm(context, tr('مسح كل البيانات'), tr('تُحذف كل الحسابات والقيود من هذا الجهاز. احفظ نسخة احتياطية قبل ذلك.'), yes: tr('امسح'), danger: true);
                      if (!ok || !context.mounted) return;
                      final sure = await confirm(context, tr('متأكد؟'), tr('لا يمكن التراجع عن هذا.'), yes: tr('نعم، امسح الكل'), danger: true);
                      if (sure) {
                        l.wipe();
                        if (context.mounted) toast(context, tr('مُسح الدفتر'));
                      }
                    },
                  ),
                ]),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The arrow of a row, with a small lock before it while he is not a member.
Widget _more(BuildContext c) => Row(mainAxisSize: MainAxisSize.min, children: [
      lockMark(c),
      const SizedBox(width: 4),
      Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right, size: 18, color: mutedOf(c)),
    ]);

class _CurrenciesScreen extends StatelessWidget {
  const _CurrenciesScreen();
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      appBar: AppBar(title: Text(tr('العملات'))),
      body: ListenableBuilder(
        listenable: l,
        builder: (context, _) => ListView(padding: EdgeInsets.only(top: 6, bottom: 40), children: [
          GroupCard(children: [
            for (final c in l.currencies)
              ListTile(
                leading: IconSquare(Icons.payments_rounded, color: c == l.defaultCur ? kGoldDeep : null),
                title: Text(curName(c), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: c == l.defaultCur ? Text(tr('الأساسية'), style: TextStyle(color: kGoldDeep, fontWeight: FontWeight.w700)) : null,
                trailing: Builder(
                  builder: (bc) => IconButton(
                    icon: const Icon(Icons.more_horiz_rounded),
                    onPressed: () async {
                      final used = l.entries.any((e) => e.cur == c);
                      final v = await showGlassMenuFrom<String>(bc, [
                        if (c != l.defaultCur) MenuItem('def', tr('اجعلها الأساسية'), Icons.star_rounded),
                        MenuItem('rename', tr('إعادة التسمية'), Icons.edit_rounded),
                        if (!used && l.currencies.length > 1) MenuItem('del', tr('حذف'), Icons.delete_outline_rounded, kRed),
                      ]);
                      if (v == 'def') {
                        l.defaultCur = c;
                        l.touch();
                      } else if (v == 'rename' && context.mounted) {
                        final n = await askText(context, tr('اسم العملة'), initial: c);
                        if (n == null || n.isEmpty || n == c || l.currencies.contains(n)) return;
                        l.currencies[l.currencies.indexOf(c)] = n;
                        for (final e in l.entries) {
                          if (e.cur == c) e.cur = n;
                        }
                        for (final a in l.accounts) {
                          if (a.cur == c) a.cur = n;
                        }
                        if (l.defaultCur == c) l.defaultCur = n;
                        l.touch();
                      } else if (v == 'del') {
                        l.currencies.remove(c);
                        if (l.defaultCur == c) l.defaultCur = l.currencies.first;
                        l.touch();
                      }
                    },
                  ),
                ),
              ),
          ]),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: SoftButton(
              label: tr('عملة جديدة'),
              icon: Icons.add_rounded,
              soft: true,
              onTap: () async {
                final n = await askText(context, tr('عملة جديدة'), hint: tr('مثل: درهم، يورو، محلي'));
                if (n != null && n.isNotEmpty && !l.currencies.contains(n)) {
                  l.currencies.add(n);
                  l.touch();
                }
              },
            ),
          ),
        ]),
      ),
    );
  }
}
