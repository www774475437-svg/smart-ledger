import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/ledger.dart';
import '../services/export.dart';
import 'kit.dart';
import 'statement.dart';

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
                const PageHead(title: 'الإعدادات'),
                // the app's own card: the gold book and its name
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
                          const Text('دفتر الحسابات الذكي', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('${l.accounts.length} حساب • ${l.entries.length} قيد', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ]),
                  ),
                ),
                GroupCard(title: 'المظهر', children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: LensTabs(
                      items: const ['حسب الجهاز', 'فاتح', 'ليلي'],
                      selected: l.themeMode,
                      onChanged: (i) {
                        l.themeMode = i;
                        l.savePrefs();
                      },
                    ),
                  ),
                ]),
                GroupCard(title: 'الدفتر', children: [
                  GroupTile(
                    icon: Icons.payments_rounded,
                    title: 'العملات',
                    subtitle: '${l.currencies.join('، ')} • الأساسية: ${l.defaultCur}',
                    onTap: () => _currencies(context),
                  ),
                  GroupTile(icon: Icons.folder_copy_rounded, title: 'المجموعات', subtitle: l.groups.map((g) => g.name).join('، '), onTap: () => manageGroups(context)),
                  GroupTile(
                    icon: Icons.badge_rounded,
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
                    icon: Icons.lightbulb_rounded,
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
                ]),
                GroupCard(title: 'النسخ الاحتياطي', children: [
                  GroupTile(
                    icon: Icons.cloud_upload_rounded,
                    color: kGreen,
                    title: 'حفظ نسخة احتياطية',
                    subtitle: days < 0 ? 'لم تحفظ نسخة بعد، احفظها في الملفات أو جوجل درايف' : (days == 0 ? 'آخر نسخة اليوم' : 'آخر نسخة قبل $days يوم'),
                    titleColor: days < 0 || days > 14 ? kRed : null,
                    onTap: () => shareBackup(),
                  ),
                  GroupTile(icon: Icons.settings_backup_restore_rounded, title: 'استرجاع نسخة', subtitle: 'من ملف نسخة حفظته من قبل', onTap: () => _restore(context)),
                ]),
                GroupCard(title: 'عن التطبيق', children: [
                  GroupTile(
                    icon: Icons.send_rounded,
                    title: 'تواصل مع المطوّر',
                    subtitle: 'أبو عبد الرحمن الأثري',
                    onTap: () => launchUrl(Uri.parse('https://t.me/alhsaar4'), mode: LaunchMode.externalApplication),
                  ),
                  GroupTile(icon: Icons.info_rounded, title: 'الإصدار', trailing: Text('1.0.$kVersion', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700))),
                ]),
                GroupCard(children: [
                  GroupTile(
                    icon: Icons.delete_forever_rounded,
                    color: kRed,
                    title: 'مسح كل البيانات',
                    titleColor: kRed,
                    onTap: () async {
                      final ok = await confirm(context, 'مسح كل البيانات', 'تُحذف كل الحسابات والقيود من هذا الجهاز. احفظ نسخة احتياطية قبل ذلك.', yes: 'امسح', danger: true);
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
