import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/export.dart';
import '../services/rates.dart';
import 'kit.dart';
import 'shop_ui.dart';
import 'sign_in.dart';
import 'plus_screen.dart';
import 'perks_ui.dart';
import '../services/perks.dart';
import '../services/plus.dart';
import 'dev_panel.dart';
import 'lock.dart';
import 'rates_screen.dart';
import 'statement.dart';
import 'history.dart';
import 'assistant.dart';
import '../services/ai.dart';
import 'voice_setup.dart';
import 'welcome.dart';
import '../services/whisper.dart';
import 'account_page.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io' show Platform;
import '../services/cloud.dart';
import '../services/account.dart' as acct;

const kVersion = String.fromEnvironment('BUILD', defaultValue: 'dev');

/// Where he rates the app: the App Store on Apple, Google Play elsewhere.
String rateLink() {
  try {
    if (Platform.isIOS || Platform.isMacOS) return 'https://apps.apple.com/app/id6844375966?action=write-review';
  } catch (_) {}
  return 'https://play.google.com/store/apps/details?id=com.abualathari.smart_ledger';
}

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
            List<Widget> look(BuildContext context) => [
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
                          style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
                      onTap: () => _language(bc),
                    ),
                  ),
                ]),
            ];
            List<Widget> book(BuildContext context) => [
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
            ];
            List<Widget> voice(BuildContext context) => [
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
            ];
            List<Widget> rates(BuildContext context) => [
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
            ];
            List<Widget> lock(BuildContext context) => [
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
            ];
            List<Widget> backup(BuildContext context) => [
                GroupCard(title: tr('النسخ الاحتياطي'), children: [
                  if (acct.Account.needed && acct.Account.I.complete)
                    ListenableBuilder(
                      listenable: Cloud.I,
                      builder: (context, _) => GroupTile(
                        icon: CupertinoIcons.checkmark_shield_fill,
                        color: kGreen,
                        title: tr('كل شيء محفوظ في حسابك'),
                        subtitle: Cloud.I.last == 0
                            ? tr('الحسابات والقيود وصور الإيصالات تُحفظ وحدها، وترجع حين تدخل من أي جوال')
                            : tr('تُحفظ وحدها في حسابك • آخر حفظ {0} {1}', [dateText(DateTime.fromMillisecondsSinceEpoch(Cloud.I.last)), timeText(DateTime.fromMillisecondsSinceEpoch(Cloud.I.last))]),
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
                    subtitle: days < 0 ? tr('نسخة في ملف تحفظه حيث شئت') : (days == 0 ? tr('آخر نسخة اليوم') : tr('آخر نسخة قبل {0} يوم', [days])),
                    onTap: () => shareBackup(),
                  ),
                  GroupTile(icon: CupertinoIcons.arrow_counterclockwise, title: tr('استرجاع نسخة'), subtitle: tr('من ملف نسخة حفظته من قبل'), onTap: () => _restore(context)),
                  GroupTile(
                    icon: CupertinoIcons.doc_text_search,
                    title: tr('سجل الدفتر كله'),
                    subtitle: tr('من كتب ومن عدّل ومن حذف، ولا يُمحى منه شيء'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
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
            ];
            List<Widget> bells(BuildContext context) => [
                GroupCard(title: tr('التنبيهات'), children: [
                  GroupTile(
                    icon: l.bells ? CupertinoIcons.bell_fill : CupertinoIcons.bell_slash,
                    title: tr('تنبيهات الزبائن'),
                    subtitle: l.bells ? tr('تصلك تنبيهات كل زبون جرسه مضاء') : tr('مطفأة للجميع: ردودهم تُحفظ ولا تُعلن'),
                    trailing: Switch.adaptive(
                        value: l.bells,
                        onChanged: (v) {
                          l.bells = v;
                          l.savePrefs();
                        }),
                  ),
                ]),
              ];
            List<Widget> perks(BuildContext context) => [
                ListenableBuilder(
                  listenable: Listenable.merge([Plus.I, Perks.I]),
                  builder: (context, _) => GroupCard(children: [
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
              ];
            List<Widget> about(BuildContext context) => [
                GroupCard(children: [
                  GroupTile(icon: CupertinoIcons.book, title: tr('شرح التطبيق'), subtitle: tr('جولة في الدفتر وأزراره'), onTap: () => showWelcome(context)),
                  GroupTile(
                    icon: CupertinoIcons.hand_thumbsup,
                    title: tr('قيّمنا'),
                    subtitle: tr('تقييمك يرفع التطبيق في المتجر'),
                    onTap: () => launchUrl(Uri.parse(rateLink()), mode: LaunchMode.externalApplication),
                  ),
                ]),
              ];
            return ListView(
              padding: EdgeInsets.only(bottom: barRoom(context)),
              children: [
                PageHead(title: tr('الإعدادات')),
                // the membership first, the full width
                const PlusCard(),
                // who he is: name, number and the member badge; it opens his page
                const AccountSummary(),
                // «خانة المطوّر», once opened by the fifteen taps, for his own account only
                ListenableBuilder(
                  listenable: Listenable.merge([devShown, acct.Account.I]),
                  builder: (context, _) => devShown.value && acct.Account.I.isDev
                      ? GroupCard(children: [
                          GroupTile(
                            icon: CupertinoIcons.hammer_fill,
                            color: const Color(0xFF1C1C1E),
                            title: tr('خانة المطوّر'),
                            subtitle: tr('المشتركون والدخل والاستعمال'),
                            onTap: () => openDev(context),
                          ),
                        ])
                      : const SizedBox.shrink(),
                ),
                // the helper that answers about the book
                if (Ai.I.on)
                  GroupCard(children: [
                    GroupTile(
                      icon: CupertinoIcons.lightbulb_fill,
                      color: const Color(0xFFAF52DE),
                      title: tr('المساعد'),
                      subtitle: tr('اسأل عن دفترك: تلخيص، ومن تأخر، ورسالة تذكير'),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AssistantScreen())),
                    ),
                  ]),
                // the shop's things: one switch, and one tidy page when it is on
                GroupCard(children: [
                  GroupTile(
                    icon: CupertinoIcons.building_2_fill,
                    color: kGreen,
                    title: tr('وضع التاجر'),
                    subtitle: l.shop ? tr('مفعّل: تظهر لك أشياء المحل') : tr('فعّله إن كان الدفتر لمحلّك: طرق الدفع والمطالبات وغيرها'),
                    trailing: Switch.adaptive(value: l.shop, onChanged: (v) => l.setMerchant(v)),
                  ),
                  if (l.shop)
                    GroupTile(
                      icon: CupertinoIcons.bag_fill,
                      color: kGoldDeep,
                      title: tr('محلّي'),
                      subtitle: tr('اسم المحل وطرق الدفع والعمال وإشعارات الزبائن'),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ShopScreen())),
                    ),
                ]),
                GroupCard(children: [
                  _go(context, CupertinoIcons.book, tr('الدفتر'), tr('العملات، وسعر الصرف، والمجموعات، والتنبيهات'), (c) => [...book(c), ...rates(c), ...bells(c), ...voice(c)]),
                  _go(context, CupertinoIcons.paintbrush, tr('المظهر واللغة'), tr('فاتح أو ليلي، ولغة التطبيق'), look),
                  _go(context, CupertinoIcons.checkmark_shield, tr('النسخ الاحتياطي والأمان'), tr('النسخ، والاسترجاع، وقفل البصمة'), (c) => [...backup(c), ...lock(c)]),
                  _go(context, CupertinoIcons.checkmark_seal, tr('ميزات العضوية'), tr('نماذج الكشوف، والأيقونة، والإرسال التلقائي'), perks),
                  _go(context, CupertinoIcons.question_circle, tr('المساعدة وعن التطبيق'), tr('شرح التطبيق، وتقييمه'), about),
                ]),
                // the version, small and grey; fifteen taps on it open «خانة المطوّر»
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => versionTapped(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                    child: Text(tr('دفتر الحسابات الذكي – الإصدار {0}', ['1.0.$kVersion']), textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: mutedOf(context))),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(tr('أبو عبد الرحمن أحمد الأثري'), textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: mutedOf(context).withValues(alpha: 0.7))),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A row of the settings that opens its own page of options.
Widget _go(BuildContext context, IconData icon, String title, String sub, List<Widget> Function(BuildContext) body) => GroupTile(
      icon: icon,
      title: title,
      subtitle: sub,
      trailing: Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right, size: 18, color: mutedOf(context)),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _SetPage(title, body))),
    );

class _SetPage extends StatelessWidget {
  final String title;
  final List<Widget> Function(BuildContext) body;
  const _SetPage(this.title, this.body);
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListenableBuilder(
          listenable: Listenable.merge([Ledger.I, Cloud.I]),
          builder: (context, _) => ListView(padding: const EdgeInsets.only(top: 6, bottom: 40), children: body(context)),
        ),
      );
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
                leading: IconSquare(Icons.payments_rounded, color: c == l.defaultCur ? const Color(0xFF34C759) : null),
                title: Text(curName(c), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: c == l.defaultCur ? Text(tr('الأساسية'), style: TextStyle(color: kGoldDeep, fontWeight: FontWeight.w600)) : null,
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
