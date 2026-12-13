import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../services/export.dart';
import 'entry.dart';
import '../l10n/tr.dart';
import 'kit.dart';
import 'perks_ui.dart';
import 'plus_screen.dart';
import 'reminders.dart';
import 'about.dart';
import 'history.dart';
import 'extras.dart';
import 'links_ui.dart';

/// Opens WhatsApp with a gentle reminder of what he is owed, ready to send.
Future<void> sendDebtReminder(BuildContext c, Account a) async {
  final t = debtReminderText(a);
  if (t == null) {
    toast(c, tr('لا يوجد له مبلغ عندك يُذكَّر به'), bad: true);
    return;
  }
  final ok = await sendWhatsApp(t, phone: a.phone);
  if (!ok && c.mounted) toast(c, tr('تعذّر فتح واتساب'), bad: true);
}

/// Makes a PDF and opens the share sheet, telling which of the two failed.
Future<void> makeAndSharePdf(BuildContext c, Future<dynamic> Function() make, String name) async {
  toast(c, tr('يُجهَّز الملف…'));
  dynamic bytes;
  try {
    bytes = await make();
  } catch (e) {
    debugPrint('pdf: $e');
    if (c.mounted) toast(c, tr('تعذّر إنشاء ملف PDF'), bad: true);
    return;
  }
  try {
    await sharePdf(bytes, name);
  } catch (e) {
    debugPrint('share: $e');
    if (c.mounted) toast(c, tr('تعذّر فتح المشاركة'), bad: true);
  }
}

Future<void> openStatement(BuildContext c, Account a) =>
    Navigator.of(c).push(MaterialPageRoute(builder: (_) => StatementScreen(accId: a.id)));

/// «كشف الحساب»: the balance at the top, then every line by month with the balance after it,
/// and the two buttons that write the next line.
class StatementScreen extends StatefulWidget {
  final String accId;
  const StatementScreen({super.key, required this.accId});
  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  int _period = 0; // all, this month, 3 months, this year
  String? _cur;
  final _q = TextEditingController();

  Ledger get l => Ledger.I;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  int? get _from {
    final now = DateTime.now();
    switch (_period) {
      case 1:
        return DateTime(now.year, now.month).millisecondsSinceEpoch;
      case 2:
        return DateTime(now.year, now.month - 2).millisecondsSinceEpoch;
      case 3:
        return DateTime(now.year).millisecondsSinceEpoch;
      default:
        return null;
    }
  }

  Future<void> _menu(BuildContext bc, Account a) async {
    final v = await showGlassMenuFrom<String>(bc, [
      MenuItem('hist', tr('سجل التغييرات'), Icons.history_rounded),
      MenuItem('csv', tr('جدول إكسل'), Icons.grid_on_rounded),
      MenuItem('style', tr('نموذج الكشف'), Icons.style_rounded),
      MenuItem('share', tr('مشاركة نصًّا'), Icons.ios_share_rounded),
      MenuItem('sms', tr('رسالة نصية'), Icons.sms_rounded),
      MenuItem('settle', tr('إغلاق الرصيد (تصفير)'), Icons.done_all_rounded),
      MenuItem('forgive', tr('سامح في الباقي'), CupertinoIcons.heart),
      MenuItem('inst', tr('تقسيط المبلغ'), Icons.event_repeat_rounded),
      MenuItem('limit', tr('سقف الحساب'), Icons.speed_rounded),
      MenuItem('confirm', tr('مصادقة على الرصيد'), Icons.verified_rounded),
      if (Ledger.I.shop) MenuItem('pay', tr('طالبه بالسداد'), Icons.request_quote_rounded),
      MenuItem('merge', tr('دمج مع حساب آخر'), Icons.merge_type_rounded),
      MenuItem('del', tr('حذف الحساب'), Icons.delete_outline_rounded, kRed),
    ]);
    if (v == null || !mounted) return;
    switch (v) {
      case 'hist':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => HistoryScreen(accId: a.id)));
        break;
      case 'csv':
        await shareStatementCsv(a);
        break;
      case 'share':
        try {
          await shareText(statementText(a), subject: tr('كشف حساب {0}', [a.name]));
        } catch (e) {
          debugPrint('share: $e');
          if (mounted) toast(context, tr('تعذّر فتح المشاركة'), bad: true);
        }
        break;
      case 'style':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StylesScreen()));
        break;
      case 'sms':
        await sendSms(statementText(a, last: 6), phone: a.phone);
        break;
      case 'settle':
        if (l.isSettled(a.id)) {
          toast(context, tr('الحساب خالص أصلًا'));
          break;
        }
        final closeIt = await confirm(context, tr('إغلاق الرصيد'), tr('يُكتب قيد يجعل رصيد {0} صفرًا في كل العملات، ويبقى الكشف كما هو. هل تم السداد؟', [a.name]), yes: tr('أغلق الرصيد'));
        if (closeIt) {
          l.settle(a.id);
          if (mounted) toast(context, tr('صار الحساب خالصًا'));
        }
        break;
      case 'forgive':
        await forgiveFlow(context, a);
        break;
      case 'inst':
        await addInstalmentsFlow(context, a);
        break;
      case 'limit':
        final t = await askText(context, tr('سقف الحساب ({0})', [a.cur]),
            initial: a.limit == null ? '' : money(a.limit!).replaceAll(',', ''), hint: tr('أعلى مبلغ يكون عنده لك، اتركه فارغًا لإلغائه'), type: const TextInputType.numberWithOptions(decimal: true));
        if (t == null) break;
        a.limit = double.tryParse(westDigits(t).replaceAll(',', ''));
        if (a.limit != null && a.limit! <= 0) a.limit = null;
        l.touch();
        if (mounted) toast(context, a.limit == null ? tr('أُلغي السقف') : tr('السقف: {0} {1}', [money(a.limit!), a.cur]));
        break;
      case 'pay':
        await sendPayLink(context, a);
        break;
      case 'confirm':
        // by a link he answers himself, or written here when he agreed in front of the shop
        final how = await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (bc) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(tr('مصادقة على الرصيد'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                GroupCard(children: [
                  GroupTile(
                      icon: CupertinoIcons.link,
                      color: kGreen,
                      title: tr('أرسل رابط المصادقة'),
                      subtitle: tr('يفتحه الزبون بلا تطبيق، فيقرّ أو يعترض على كل قيد، ويصلك ردّه فورًا'),
                      onTap: () => Navigator.pop(bc, 'link')),
                  GroupTile(icon: Icons.verified_rounded, color: kGoldDeep, title: tr('وافق أمامي'), subtitle: tr('سجّل موافقته الآن، وأضف صورة إن شئت'), onTap: () => Navigator.pop(bc, 'here')),
                ]),
              ]),
            ),
          ),
        );
        if (how == null || !mounted) break;
        if (how == 'link') {
          await sendConfirmLink(context, a);
          break;
        }
        final b = l.balances(a.id).entries.where((e) => e.value != 0).map((e) => '${balanceWords(e.value)} ${money(e.value.abs())} ${e.key}').join(tr('، '));
        final agreed = await confirm(context, tr('مصادقة على الرصيد'), tr('هل وافق {0} على أن الرصيد: {1}؟\nيُحفظ تاريخ اليوم معه ويظهر في الكشف.', [a.name, b.isEmpty ? tr('الحساب خالص') : b]),
            yes: tr('وافق'));
        if (agreed) {
          a.confirmedAt = DateTime.now().millisecondsSinceEpoch;
          a.confirmedText = b.isEmpty ? tr('الحساب خالص') : b;
          History.add('confirm', a.id, text: a.confirmedText!);
          l.touch();
          if (mounted) toast(context, tr('حُفظت المصادقة'));
          if (mounted) await addConfirmPhoto(context, a);
        }
        break;
      case 'merge':
        final o = await pickAccount(context, except: a.id, title: tr('ادمج «{0}» في…', [a.name]));
        if (o == null || !mounted) break;
        final mergeIt = await confirm(context, tr('دمج الحسابين'), tr('تنتقل كل قيود «{0}» إلى «{1}» ويُحذف «{2}». لا يمكن التراجع.', [a.name, o.name, a.name]), yes: tr('ادمج'), danger: true);
        if (mergeIt && mounted) {
          l.mergeAccounts(a.id, o.id);
          Navigator.of(context).pop();
          openStatement(context, o);
        }
        break;
      case 'del':
        if (await deleteAccountAsk(context, a) && mounted) Navigator.of(context).pop();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) {
        final a = l.account(widget.accId);
        if (a == null) return const Scaffold(body: SizedBox.shrink());
        final all = l.entriesOf(a.id);
        final curs = all.map((e) => e.cur).toSet().toList();
        if (_cur != null && !curs.contains(_cur)) _cur = null;
        // the running balance is worked out over every line, then the lines shown are chosen
        final run = <String, double>{};
        final rows = <(Entry, double)>[];
        for (final e in all) {
          run[e.cur] = (run[e.cur] ?? 0) + e.signed;
          rows.add((e, run[e.cur]!));
        }
        final from = _from;
        final k = normName(_q.text);
        final shown = rows.reversed.where((r) {
          if (from != null && r.$1.date < from) return false;
          if (_cur != null && r.$1.cur != _cur) return false;
          if (k.isNotEmpty) {
            final amt = double.tryParse(westDigits(_q.text.trim()).replaceAll(',', ''));
            if (!(normName(r.$1.note).contains(k) || (amt != null && r.$1.amount == amt))) return false;
          }
          return true;
        }).toList();

        return Scaffold(
          appBar: AppBar(
            title: GestureDetector(onTap: () => editAccount(context, a), child: Text(a.name)),
            actions: [
              Builder(builder: (bc) => IconButton(tooltip: tr('المزيد'), onPressed: () => _menu(bc, a), icon: const Icon(CupertinoIcons.ellipsis_circle))),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 100),
            children: [
              // «بحث في الكشف», above the name
              Padding(
                padding: EdgeInsets.fromLTRB(16, 2, 16, 8),
                child: TextField(
                  controller: _q,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: tr('بحث في الكشف'),
                    prefixIcon: Icon(Icons.manage_search_rounded),
                    suffixIcon: _q.text.isEmpty ? null : IconButton(icon: Icon(Icons.close_rounded), onPressed: () => setState(_q.clear)),
                  ),
                ),
              ),
              _Hero(a: a),
              LinkStatus(a),
              _quickRow(a),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: LensTabs(items: [tr('الكل'), tr('هذا الشهر'), tr('3 أشهر'), tr('هذه السنة')], selected: _period, onChanged: (i) => setState(() => _period = i)),
              ),
              if (curs.length > 1)
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Pills<String?>(
                    scroll: true,
                    values: [null, ...curs],
                    selected: _cur,
                    label: (c) => c == null ? tr('كل العملات') : curName(c),
                    onChanged: (c) => setState(() => _cur = c),
                  ),
                ),
              if (all.isEmpty)
                Padding(
                  padding: EdgeInsets.all(40),
                  child: Text(tr('لا حركات بعد.\nاكتب أول قيد من الزرين في الأسفل.'),
                      textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.8, fontSize: 15)),
                )
              else if (shown.isEmpty)
                Padding(
                  padding: EdgeInsets.all(40),
                  child: Text(tr('لا شيء في هذه المدة'), textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontSize: 15)),
                )
              else
                ..._months(shown),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: Row(children: [
                Expanded(child: SoftButton(label: tr('عنده لي'), icon: CupertinoIcons.arrow_up, color: kGreen, onTap: () => openEntry(context, acc: a, dir: kOwedToMe))),
                SizedBox(width: 10),
                Expanded(child: SoftButton(label: tr('عندي له'), icon: CupertinoIcons.arrow_down, color: kRed, onTap: () => openEntry(context, acc: a, dir: kIOwe))),
              ]),
            ),
          ),
        );
      },
    );
  }

  Widget _quickRow(Account a) {
    Widget b(IconData i, String t, VoidCallback f, {Color? c}) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: () => explain(context, aboutOf(t)),
            child: Column(children: [
            GlassCircle(i, size: 50, onTap: f, color: c),
            const SizedBox(height: 5),
            Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
          ]),
          ),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Row(children: [
        b(CupertinoIcons.chat_bubble_2_fill, tr('واتساب'), () async {
          final ok = await sendWhatsApp(statementText(a), phone: a.phone);
          if (!ok && mounted) toast(context, tr('تعذّر فتح واتساب'), bad: true);
        }, c: const Color(0xFF25A35A)),
        b(Icons.picture_as_pdf_rounded, 'PDF', () => makeAndSharePdf(context, () => statementPdf(a, from: _from), tr('كشف حساب {0}', [a.name])), c: const Color(0xFFD9542B)),
        b(CupertinoIcons.bell_circle_fill, tr('ذكّره'), () => _remindSheet(a), c: kGoldDeep),
        b(CupertinoIcons.alarm, tr('تنبيه'), () => addReminderFlow(context, a)),
        b(CupertinoIcons.arrow_right_arrow_left, tr('تحويل'), () => openTransfer(context, from: a)),
        b(CupertinoIcons.doc_richtext, tr('إيصال'), () async {
          final es = l.entriesOf(a.id);
          if (es.isEmpty) {
            toast(context, tr('لا حركات بعد.\nاكتب أول قيد من الزرين في الأسفل.'), bad: true);
            return;
          }
          await shareReceipt(context, es.last);
        }, c: const Color(0xFF007AFF)),
        b(Icons.send_and_archive_rounded, tr('تلقائي'), () async {
          if (!await needAuto(context) || !mounted) return;
          await showAutoSheet(context, a);
        }),
      ]),
    );
  }

  /// «ذكّره»: by WhatsApp, by a text message, or a call.
  Future<void> _remindSheet(Account a) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (bc) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('ذكّر {0}', [a.name]), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            GroupCard(children: [
              GroupTile(icon: CupertinoIcons.chat_bubble_2_fill, color: const Color(0xFF25A35A), title: tr('واتساب'), subtitle: tr('رسالة التذكير جاهزة في واتساب'), onTap: () => Navigator.pop(bc, 'wa')),
              GroupTile(icon: CupertinoIcons.chat_bubble_text_fill, title: tr('رسالة نصية'), subtitle: tr('الرسالة نفسها في الرسائل العادية'), onTap: () => Navigator.pop(bc, 'sms')),
              if (Ledger.I.shop) GroupTile(icon: Icons.request_quote_rounded, color: kGoldDeep, title: tr('طالبه بالسداد'), subtitle: tr('رابط يرسل منه صورة الحوالة مرة واحدة'), onTap: () => Navigator.pop(bc, 'pay')),
              GroupTile(icon: CupertinoIcons.phone_fill, color: kGreen, title: tr('اتصال'), subtitle: a.phone.isEmpty ? tr('لا يوجد رقم له، أضفه من «تعديل الحساب»') : a.phone, onTap: () => Navigator.pop(bc, 'call')),
            ]),
          ]),
        ),
      ),
    );
    if (v == null || !mounted) return;
    if (v == 'pay') {
      await sendPayLink(context, a);
      return;
    }
    if (v == 'call') {
      if (a.phone.isEmpty) {
        toast(context, tr('لا يوجد رقم له، أضفه من «تعديل الحساب»'), bad: true);
        return;
      }
      await callPhone(a.phone);
      return;
    }
    final t = debtReminderText(a);
    if (t == null) {
      toast(context, tr('لا يوجد له مبلغ عندك يُذكَّر به'), bad: true);
      return;
    }
    if (v == 'wa') {
      final ok = await sendWhatsApp(t, phone: a.phone);
      if (!ok && mounted) toast(context, tr('تعذّر فتح واتساب'), bad: true);
    } else {
      await sendSms(t, phone: a.phone);
    }
  }

  List<Widget> _months(List<(Entry, double)> rows) {
    final out = <Widget>[];
    var i = 0;
    while (i < rows.length) {
      final d = DateTime.fromMillisecondsSinceEpoch(rows[i].$1.date);
      final key = d.year * 100 + d.month;
      final group = <(Entry, double)>[];
      while (i < rows.length) {
        final x = DateTime.fromMillisecondsSinceEpoch(rows[i].$1.date);
        if (x.year * 100 + x.month != key) break;
        group.add(rows[i]);
        i++;
      }
      double toMe = 0, iOwe = 0;
      for (final r in group) {
        if (r.$1.dir > 0) {
          toMe += r.$1.amount;
        } else {
          iOwe += r.$1.amount;
        }
      }
      out.add(GroupCard(
        title: monthText(d),
        action: Text('${toMe > 0 ? '+${money(toMe)}' : ''}${toMe > 0 && iOwe > 0 ? '  ' : ''}${iOwe > 0 ? '−${money(iOwe)}' : ''}',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
        children: [for (final r in group) _EntryRow(e: r.$1, run: r.$2)],
      ));
    }
    return out;
  }
}

class _Hero extends StatelessWidget {
  final Account a;
  const _Hero({required this.a});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final dark = isDark(context);
    final b = l.balances(a.id).entries.where((e) => e.value != 0).toList()
      ..sort((x, y) => x.key == a.cur ? -1 : (y.key == a.cur ? 1 : 0));
    final lim = a.limit;
    final owed = l.balances(a.id)[a.cur] ?? 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          color: Theme.of(context).colorScheme.surface,
          boxShadow: dark ? null : const [BoxShadow(color: Color(0x0F000000), blurRadius: 16, offset: Offset(0, 4))],
        ),
        child: Column(children: [
          Row(children: [
            NameCircle(a.name, size: 52),
            SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(a.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 6),
                ]),
                Text(tr('{0} • {1} قيد{2}', [l.group(a.groupId)?.name ?? '', l.countOf(a.id), a.phone.isNotEmpty ? ' • ${a.phone}' : '']),
                    style: TextStyle(color: mutedOf(context), fontSize: 12.5, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                // the buttons of the top, one look: edit, the bell, the confirmed balance
                Wrap(spacing: 6, runSpacing: 6, children: [
                  TopPill(icon: CupertinoIcons.pencil, label: tr('تعديل'), onTap: () => editAccount(context, a)),
                  TopPill(
                    icon: a.mute || !Ledger.I.bells ? CupertinoIcons.bell_slash : CupertinoIcons.bell_fill,
                    label: a.mute || !Ledger.I.bells ? tr('الجرس مطفأ') : tr('الجرس'),
                    color: a.mute || !Ledger.I.bells ? mutedOf(context) : kGoldDeep,
                    onLongPress: () => explain(context, aboutOf(tr('جرس هذا الزبون'))),
                    onTap: () {
                      a.mute = !a.mute;
                      Ledger.I.touch();
                      toast(context, a.mute ? tr('أُطفئ جرس {0}: لا تصلك تنبيهاته', [a.name]) : tr('أُضيء جرس {0}: تصلك تنبيهاته', [a.name]));
                    },
                  ),
                  if (a.confirmedAt != null) TopPill(icon: Icons.verified_rounded, label: tr('صادق'), color: kGreen, onTap: () => showConfirmation(context, a)),
                ]),
              ]),
            ),
          ]),
          SizedBox(height: 14),
          if (b.isEmpty)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.check_circle_rounded, color: kGreen),
              SizedBox(width: 6),
              Text(tr('الحساب خالص'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: inkOf(context))),
            ])
          else
            for (final e in b)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 2),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(e.value > 0 ? tr('عنده لي ') : tr('عندي له '), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: e.value > 0 ? kGreen : kRed)),
                  Text(money(e.value.abs()), style: TextStyle(fontSize: e.key == b.first.key ? 30 : 20, fontWeight: FontWeight.w700, color: e.value > 0 ? kGreen : kRed)),
                  Text(' ${curName(e.key)}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: mutedOf(context))),
                ]),
              ),
          ...(() {
            final main = b.isEmpty ? null : b.first;
            if (main == null) return const <Widget>[];
            final (lent, paid) = l.lentAndPaid(a.id, main.key);
            if (lent <= 0 || paid <= 0) return const <Widget>[];
            final f = (paid / lent).clamp(0.0, 1.0);
            final tone = main.value > 0 ? const Color(0xFF34C759) : const Color(0xFF007AFF);
            return <Widget>[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: f),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: tone.withValues(alpha: 0.14), color: tone),
                ),
              ),
              const SizedBox(height: 5),
              Row(children: [
                Expanded(
                  child: Text(tr('سُدّد {0} من {1}', [money(paid), money(lent)]),
                      style: TextStyle(fontSize: 12.5, color: mutedOf(context), fontWeight: FontWeight.w600)),
                ),
                Text('${(f * 100).round()}%', style: TextStyle(fontSize: 12.5, color: tone, fontWeight: FontWeight.w700)),
              ]),
            ];
          })(),
          if (lim != null && lim > 0) ...[
            SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (owed / lim).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: mutedOf(context).withValues(alpha: 0.15),
                color: owed > lim ? kRed : (owed > lim * 0.8 ? kGoldDeep : kGreen),
              ),
            ),
            SizedBox(height: 4),
            Text(tr('السقف {0} {1}{2}', [money(lim), a.cur, owed > lim ? tr(' • تجاوزه') : '']),
                style: TextStyle(fontSize: 12, color: owed > lim ? kRed : mutedOf(context), fontWeight: FontWeight.w600)),
          ],
        ]),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  final Entry e;
  final double run;
  const _EntryRow({required this.e, required this.run});

  Future<void> _menu(BuildContext context) async {
    final l = Ledger.I;
    final v = await showGlassMenuFrom<String>(context, [
      MenuItem('edit', tr('تعديل'), Icons.edit_rounded),
      MenuItem('copy', tr('تكرار القيد اليوم'), Icons.copy_all_rounded),
      MenuItem('receipt', tr('أرسل إيصالًا صورة'), CupertinoIcons.doc_richtext),
      if (e.photo != null) MenuItem('photo', tr('صورة الإيصال'), Icons.image_rounded),
      MenuItem('text', tr('نسخ النص'), Icons.content_copy_rounded),
      MenuItem('del', tr('حذف'), Icons.delete_outline_rounded, kRed),
    ]);
    if (v == null || !context.mounted) return;
    switch (v) {
      case 'edit':
        openEntry(context, edit: e);
        break;
      case 'copy':
        l.addEntry(acc: e.acc, amount: e.amount, dir: e.dir, cur: e.cur, note: e.note);
        toast(context, tr('كُرّر القيد بتاريخ اليوم'));
        break;
      case 'receipt':
        await shareReceipt(context, e);
        break;
      case 'photo':
        final b = await Photos.get(e.id);
        if (b != null && context.mounted) showPhoto(context, b);
        break;
      case 'text':
        final d = DateTime.fromMillisecondsSinceEpoch(e.date);
        await Clipboard.setData(ClipboardData(text: '${dateText(d)} ${e.dir > 0 ? tr('عنده لي') : tr('عندي له')} ${money(e.amount)} ${curName(e.cur)}${e.note.isEmpty ? '' : ' - ${e.note}'}'));
        if (context.mounted) toast(context, tr('نُسخ'));
        break;
      case 'del':
        final ok = await confirm(context, tr('حذف القيد'), e.link != null ? tr('هذا قيد تحويل، وسيُحذف معه القيد المقابل.') : tr('هل تريد حذف هذا القيد؟'), yes: tr('احذف'), danger: true);
        if (ok) {
          l.deleteEntry(e);
          if (e.photo != null) Photos.remove(e.id);
          if (context.mounted) toast(context, tr('حُذف القيد'));
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = DateTime.fromMillisecondsSinceEpoch(e.date);
    final c = e.dir > 0 ? kGreen : kRed;
    return InkWell(
      onTap: () => openEntry(context, edit: e),
      onLongPress: () {
        HapticFeedback.mediumImpact();
        _menu(context);
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 10, 14, 10),
        child: Row(children: [
          Container(
            width: 50,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: c.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text('${d.day}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c, height: 1.1)),
              Text(kMonths[d.month - 1], style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: c)),
            ]),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.note.isEmpty ? (e.dir > 0 ? tr('عنده لي') : tr('عندي له')) : e.note,
                  maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.45)),
              SizedBox(height: 2),
              Row(children: [
                Text(timeText(d), style: TextStyle(fontSize: 12, color: mutedOf(context), fontWeight: FontWeight.w500)),
                if (e.forgiven) ...[const SizedBox(width: 6), const Icon(CupertinoIcons.heart_fill, size: 13, color: Color(0xFFAF52DE))],
                if (e.link != null) ...[const SizedBox(width: 6), Icon(Icons.swap_horiz_rounded, size: 15, color: mutedOf(context))],
                if (e.photo != null) ...[const SizedBox(width: 6), Icon(Icons.image_rounded, size: 15, color: mutedOf(context))],
                LinkMark(e),
                SizedBox(width: 8),
                Flexible(
                  child: Text(tr('الرصيد {0}', [run == 0 ? tr('خالص') : '${money(run.abs())} ${run > 0 ? tr('لك') : tr('عليك')}']),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: mutedOf(context), fontWeight: FontWeight.w500)),
                ),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${e.dir > 0 ? '+' : '−'}${money(e.amount)}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: c)),
            Text(curName(e.cur), style: TextStyle(fontSize: 11.5, color: mutedOf(context), fontWeight: FontWeight.w500)),
          ]),
        ]),
      ),
    );
  }
}

// ───────────────────────── the account itself ─────────────────────────

Future<Account?> newAccount(BuildContext c, {String? groupId}) =>
    showModalBottomSheet<Account>(context: c, isScrollControlled: true, useSafeArea: true, builder: (_) => _AccountSheet(groupId: groupId));

Future<void> editAccount(BuildContext c, Account a) =>
    showModalBottomSheet<void>(context: c, isScrollControlled: true, useSafeArea: true, builder: (_) => _AccountSheet(acc: a));

Future<bool> deleteAccountAsk(BuildContext c, Account a) async {
  final n = Ledger.I.countOf(a.id);
  final ok = await confirm(c, tr('حذف {0}', [a.name]), n == 0 ? tr('هل تريد حذف هذا الحساب؟') : tr('سيُحذف الحساب مع {0} قيد فيه، ولا يمكن التراجع. إن أردت إبقاء تاريخه فاختر «إغلاق الحساب» بدل الحذف.', [n]),
      yes: tr('احذف'), danger: true);
  if (!ok) return false;
  for (final e in Ledger.I.entriesOf(a.id)) {
    if (e.photo != null) Photos.remove(e.id);
  }
  Ledger.I.deleteAccount(a.id);
  if (c.mounted) toast(c, tr('حُذف الحساب'));
  return true;
}

class _AccountSheet extends StatefulWidget {
  final Account? acc;
  final String? groupId;
  const _AccountSheet({this.acc, this.groupId});
  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  late final _name = TextEditingController(text: widget.acc?.name ?? '');
  late final _phone = TextEditingController(text: widget.acc?.phone ?? '');
  late final _note = TextEditingController(text: widget.acc?.note ?? '');
  late String _group = widget.acc?.groupId ?? widget.groupId ?? Ledger.I.groups.first.id;
  late String _cur = widget.acc?.cur ?? Ledger.I.defaultCur;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = Ledger.I;
    final n = _name.text.trim();
    if (n.isEmpty) {
      toast(context, tr('اكتب الاسم'), bad: true);
      return;
    }
    final same = l.findByName(n);
    if (same != null && same.id != widget.acc?.id) {
      toast(context, tr('يوجد حساب بهذا الاسم'), bad: true);
      return;
    }
    if (widget.acc == null) {
      if (!await mayAddPerson(context) || !mounted) return;
      final a = l.addAccount(n, groupId: _group, cur: _cur, phone: _phone.text.trim());
      a.note = _note.text.trim();
      l.touch();
      final nav = Navigator.of(context);
      nav.pop(a);
      nav.push(MaterialPageRoute(builder: (_) => StatementScreen(accId: a.id)));
    } else {
      final old = widget.acc!;
      if (old.name != n) History.add('name', old.id, text: '${old.name} ← $n');
      if (old.phone != _phone.text.trim()) History.add('phone', old.id, text: '${old.phone.isEmpty ? '-' : old.phone} ← ${_phone.text.trim().isEmpty ? '-' : _phone.text.trim()}');
      final a = old
        ..name = n
        ..groupId = _group
        ..cur = _cur
        ..phone = _phone.text.trim()
        ..note = _note.text.trim();
      l.touch();
      toast(context, tr('حُفظ'));
      Navigator.pop(context, a);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(18, 10, 18, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(
              child: Container(
                  width: 40, height: 5, decoration: BoxDecoration(color: mutedOf(context).withValues(alpha: 0.4), borderRadius: BorderRadius.circular(3)))),
          SizedBox(height: 14),
          Text(widget.acc == null ? tr('حساب جديد') : tr('تعديل الحساب'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          SizedBox(height: 14),
          TextField(
            controller: _name,
            autofocus: widget.acc == null,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16.5),
            decoration: InputDecoration(hintText: tr('الاسم'), prefixIcon: Icon(Icons.person_rounded)),
          ),
          SizedBox(height: 10),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(hintText: tr('رقم الجوال (لإرسال الكشف بواتساب)'), prefixIcon: Icon(Icons.phone_rounded)),
          ),
          SizedBox(height: 10),
          TextField(controller: _note, decoration: InputDecoration(hintText: tr('ملاحظة (اختياري)'), prefixIcon: Icon(Icons.sticky_note_2_rounded))),
          SizedBox(height: 16),
          Text(tr('المجموعة'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
          SizedBox(height: 8),
          Pills<String>(values: [for (final g in l.groups) g.id], selected: _group, label: (id) => l.group(id)?.name ?? '', onChanged: (v) => setState(() => _group = v)),
          SizedBox(height: 16),
          Text(tr('العملة الأساسية للحساب'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
          SizedBox(height: 8),
          Pills<String>(values: l.currencies, selected: _cur, label: curName, onChanged: (v) => setState(() => _cur = v)),
          SizedBox(height: 22),
          SoftButton(label: widget.acc == null ? tr('أنشئ الحساب') : tr('حفظ'), icon: Icons.check_rounded, onTap: _save),
        ]),
      ),
    );
  }
}

// ───────────────────────── groups ─────────────────────────

Future<void> manageGroups(BuildContext c) =>
    Navigator.of(c).push(MaterialPageRoute(builder: (_) => const GroupsScreen()));

class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      appBar: AppBar(title: Text(tr('المجموعات'))),
      body: ListenableBuilder(
        listenable: l,
        builder: (context, _) => ListView(padding: EdgeInsets.only(top: 6, bottom: 40), children: [
          Padding(
            padding: EdgeInsets.fromLTRB(26, 0, 26, 6),
            child: Text(tr('رتّب حساباتك في مجموعات مثل «عام» و«موردين» و«عائلة». اسحب لتغيير الترتيب.'),
                style: TextStyle(color: mutedOf(context), height: 1.6, fontSize: 13.5)),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(24)),
              clipBehavior: Clip.antiAlias,
              child: ReorderableListView(
                shrinkWrap: true,
                physics: NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: true,
                onReorder: (o, n) {
                  if (n > o) n--;
                  final g = l.groups.removeAt(o);
                  l.groups.insert(n, g);
                  l.touch();
                },
                children: [
                  for (final g in l.groups)
                    ListTile(
                      key: ValueKey(g.id),
                      leading: IconSquare(Icons.folder_rounded),
                      title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(tr('{0} حساب', [l.accounts.where((a) => a.groupId == g.id).length]), style: TextStyle(color: mutedOf(context))),
                      trailing: Builder(
                        builder: (bc) => IconButton(
                          icon: const Icon(Icons.more_horiz_rounded),
                          onPressed: () async {
                            final v = await showGlassMenuFrom<String>(bc, [
                              MenuItem('rename', tr('إعادة التسمية'), Icons.edit_rounded),
                              if (l.groups.length > 1) MenuItem('del', tr('حذف المجموعة'), Icons.delete_outline_rounded, kRed),
                            ]);
                            if (!context.mounted) return;
                            if (v == 'rename') {
                              final n = await askText(context, tr('اسم المجموعة'), initial: g.name);
                              if (n != null && n.isNotEmpty) {
                                g.name = n;
                                l.touch();
                              }
                            } else if (v == 'del') {
                              final other = l.groups.firstWhere((x) => x.id != g.id);
                              final ok = await confirm(context, tr('حذف «{0}»', [g.name]), tr('تنتقل حساباتها إلى «{0}» ولا يُحذف منها شيء.', [other.name]), yes: tr('احذف'), danger: true);
                              if (ok) {
                                for (final a in l.accounts) {
                                  if (a.groupId == g.id) a.groupId = other.id;
                                }
                                l.groups.remove(g);
                                l.touch();
                              }
                            }
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: 16),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: SoftButton(
              label: tr('مجموعة جديدة'),
              icon: Icons.create_new_folder_rounded,
              soft: true,
              onTap: () async {
                final n = await askText(context, tr('مجموعة جديدة'), hint: tr('مثل: موردين، عائلة، عمال'));
                if (n != null && n.isNotEmpty) {
                  l.groups.add(Group(newId(), n));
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
