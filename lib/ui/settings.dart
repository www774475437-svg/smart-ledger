import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/export.dart';
import '../services/rates.dart';
import 'kit.dart';
import 'lock.dart';
import 'rates_screen.dart';
import 'statement.dart';
import 'voice_setup.dart';
import 'welcome.dart';
import '../services/whisper.dart';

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
      final how = await showGlassMenuFrom<String>(context, const [
        MenuItem('replace', 'استبدال كل ما في الدفتر بالنسخة', Icons.restore_rounded),
        MenuItem('merge', 'إضافة ما ليس عندي فقط', Icons.merge_rounded),
      ]);
      if (how == null || !context.mounted) return;
      if (how == 'replace') {
        final ok = await confirm(context, 'استرجاع النسخة', 'سيُستبدل كل ما في الدفتر الآن بما في النسخة.', yes: 'استرجع', danger: true);
        if (!ok) return;
      }
      final done = l.restore(text, replace: how == 'replace');
      if (done) {
        try {
          final j = jsonDecode(text) as Map<String, dynamic>;
          if (j['photos'] is Map) await Photos.restore((j['photos'] as Map).cast<String, dynamic>());
        } catch (_) {}
      }
      if (context.mounted) toast(context, done ? 'تم الاسترجاع: ${l.accounts.length} حساب و${l.entries.length} قيد' : 'هذا الملف ليس نسخة من الدفتر', bad: !done);
    } catch (_) {
      if (context.mounted) toast(context, 'تعذّر فتح الملف', bad: true);
    }
  }

  Future<void> _currencies(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _CurrenciesScreen()));

  Future<void> _snapshots(BuildContext context) async {
    final l = Ledger.I;
    final list = await l.snapshots();
    if (!context.mounted) return;
    if (list.isEmpty) {
      toast(context, 'لا توجد نسخ تلقائية بعد، تُحفظ أول نسخة غدًا', bad: true);
      return;
    }
    final key = await showGlassMenuFrom<String>(context, [
      for (final x in list) MenuItem(x.$1, '${dateText(x.$2)} • ${x.$3} قيد', CupertinoIcons.clock),
    ]);
    if (key == null || !context.mounted) return;
    final ok = await confirm(context, 'الرجوع إلى نسخة سابقة', 'يُستبدل الدفتر الآن بما كان عليه في ذلك اليوم.', yes: 'ارجع إليها', danger: true);
    if (!ok) return;
    final done = await l.restoreSnapshot(key);
    if (context.mounted) toast(context, done ? 'رجع الدفتر إلى تلك النسخة' : 'تعذّر الرجوع إليها', bad: !done);
  }

  Future<void> _language(BuildContext context) async {
    final l = Ledger.I;
    final v = await showGlassMenuFrom<String>(context, [for (final x in kLangs) MenuItem(x.$1, x.$2, x.$1 == l.lang ? CupertinoIcons.checkmark_alt : null)]);
    if (v == null) return;
    l.lang = v;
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
                // the app's own card: the gold mark and its name
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(24)),
                    child: Row(children: [
                      ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.asset('assets/images/icon.png', width: 60, height: 60)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tr('دفتر الحسابات الذكي'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('${l.accounts.length} • ${l.entries.length}', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ]),
                  ),
                ),
                GroupCard(title: tr('المظهر'), children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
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
                    subtitle: '${l.currencies.join('، ')} • ${l.defaultCur}',
                    onTap: () => _currencies(context),
                  ),
                  GroupTile(icon: CupertinoIcons.folder, title: tr('المجموعات'), subtitle: l.groups.map((g) => g.name).join('، '), onTap: () => manageGroups(context)),
                  GroupTile(
                    icon: CupertinoIcons.signature,
                    title: 'اسمك في الكشوف',
                    subtitle: l.ownerName.isEmpty ? 'يُكتب أسفل كل كشف PDF' : l.ownerName,
                    onTap: () async {
                      final n = await askText(context, 'اسمك في الكشوف', initial: l.ownerName, hint: 'مثل: الزوقري');
                      if (n != null) {
                        l.ownerName = n;
                        l.savePrefs();
                      }
                    },
                  ),
                  GroupTile(
                    icon: CupertinoIcons.lightbulb,
                    title: 'ملاحظات الدفتر الذكية',
                    subtitle: 'أكبر المبالغ، والحسابات الساكنة، وتجاوز السقف',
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
                    title: 'إخفاء الحسابات الخالصة',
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
                      return GroupCard(title: 'الصوت', children: [
                        GroupTile(
                          icon: CupertinoIcons.waveform,
                          color: kGoldDeep,
                          title: 'التعرّف على صوتك',
                          subtitle: l.voiceMode == 'whisper' && k != null
                              ? 'التعرّف القوي بلا إنترنت (${k == 'small' ? 'الكامل' : 'الخفيف'})'
                              : 'صوت الجوال',
                          onTap: () => askVoiceMode(context),
                        ),
                        if (k != null)
                          GroupTile(
                            icon: CupertinoIcons.trash,
                            color: kRed,
                            title: 'حذف ملف التعرّف القوي',
                            subtitle: 'يُفرغ ${Whisper.sizeMb[k]} ميغا من الجوال',
                            onTap: () async {
                              final ok = await confirm(context, 'حذف ملف الصوت', 'يرجع التطبيق إلى صوت الجوال، ويمكنك تنزيله مرة أخرى متى شئت.', yes: 'احذف', danger: true);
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
                    subtitle: 'الأسعار وحاسبة التحويل بين العملات',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RatesScreen())),
                  ),
                  GroupTile(
                    icon: CupertinoIcons.sum,
                    title: tr('المجموع بعملة واحدة'),
                    subtitle: l.showIn == null ? 'يظهر تحت المجاميع في صفحة الحسابات' : 'بـ${l.showIn}',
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
                      ? const SizedBox.shrink()
                      : GroupCard(title: tr('الأمان'), children: [
                          GroupTile(
                            icon: CupertinoIcons.lock_shield,
                            title: tr('قفل بالبصمة'),
                            subtitle: 'لا يُفتح الدفتر إلا ببصمتك أو وجهك',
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
                  GroupTile(
                    icon: CupertinoIcons.cloud_upload,
                    color: kGreen,
                    title: tr('حفظ نسخة احتياطية'),
                    subtitle: days < 0 ? 'لم تحفظ نسخة بعد، احفظها في الملفات أو جوجل درايف' : (days == 0 ? 'آخر نسخة اليوم' : 'آخر نسخة قبل $days يوم'),
                    titleColor: days < 0 || days > 14 ? kRed : null,
                    onTap: () => shareBackup(),
                  ),
                  GroupTile(icon: CupertinoIcons.arrow_counterclockwise, title: tr('استرجاع نسخة'), subtitle: 'من ملف نسخة حفظته من قبل', onTap: () => _restore(context)),
                  GroupTile(
                    icon: CupertinoIcons.clock,
                    title: tr('النسخ التلقائية'),
                    subtitle: 'نسخة كل يوم على الجوال، وتبقى آخر 7 أيام',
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
                      title: 'الرجوع إلى يوم سابق',
                      subtitle: 'من النسخ التلقائية',
                      onTap: () => _snapshots(bc),
                    ),
                  ),
                ]),
                GroupCard(title: tr('عن التطبيق'), children: [
                  GroupTile(icon: CupertinoIcons.book, title: tr('شرح التطبيق'), onTap: () => showWelcome(context)),
                  GroupTile(
                    icon: CupertinoIcons.paperplane,
                    title: tr('تواصل مع المطوّر'),
                    subtitle: 'أبو عبد الرحمن الأثري',
                    onTap: () => launchUrl(Uri.parse('https://t.me/alhsaar4'), mode: LaunchMode.externalApplication),
                  ),
                  GroupTile(icon: CupertinoIcons.info, title: tr('الإصدار'), trailing: Text('1.0.$kVersion', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700))),
                ]),
                GroupCard(children: [
                  GroupTile(
                    icon: CupertinoIcons.trash,
                    color: kRed,
                    title: tr('مسح كل البيانات'),
                    titleColor: kRed,
                    onTap: () async {
                      final ok = await confirm(context, tr('مسح كل البيانات'), 'تُحذف كل الحسابات والقيود من هذا الجهاز. احفظ نسخة احتياطية قبل ذلك.', yes: 'امسح', danger: true);
                      if (!ok || !context.mounted) return;
                      final sure = await confirm(context, 'متأكد؟', 'لا يمكن التراجع عن هذا.', yes: 'نعم، امسح الكل', danger: true);
                      if (sure) {
                        l.wipe();
                        if (context.mounted) toast(context, 'مُسح الدفتر');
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

class _CurrenciesScreen extends StatelessWidget {
  const _CurrenciesScreen();
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      appBar: AppBar(title: const Text('العملات')),
      body: ListenableBuilder(
        listenable: l,
        builder: (context, _) => ListView(padding: const EdgeInsets.only(top: 6, bottom: 40), children: [
          GroupCard(children: [
            for (final c in l.currencies)
              ListTile(
                leading: IconSquare(Icons.payments_rounded, color: c == l.defaultCur ? kGoldDeep : null),
                title: Text(c, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: c == l.defaultCur ? const Text('الأساسية', style: TextStyle(color: kGoldDeep, fontWeight: FontWeight.w700)) : null,
                trailing: Builder(
                  builder: (bc) => IconButton(
                    icon: const Icon(Icons.more_horiz_rounded),
                    onPressed: () async {
                      final used = l.entries.any((e) => e.cur == c);
                      final v = await showGlassMenuFrom<String>(bc, [
                        if (c != l.defaultCur) const MenuItem('def', 'اجعلها الأساسية', Icons.star_rounded),
                        const MenuItem('rename', 'إعادة التسمية', Icons.edit_rounded),
                        if (!used && l.currencies.length > 1) const MenuItem('del', 'حذف', Icons.delete_outline_rounded, kRed),
                      ]);
                      if (v == 'def') {
                        l.defaultCur = c;
                        l.touch();
                      } else if (v == 'rename' && context.mounted) {
                        final n = await askText(context, 'اسم العملة', initial: c);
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
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SoftButton(
              label: 'عملة جديدة',
              icon: Icons.add_rounded,
              soft: true,
              onTap: () async {
                final n = await askText(context, 'عملة جديدة', hint: 'مثل: درهم، يورو، محلي');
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
