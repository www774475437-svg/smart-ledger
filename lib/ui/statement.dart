import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../services/export.dart';
import 'entry.dart';
import '../l10n/tr.dart';
import 'kit.dart';
import 'reminders.dart';

/// Opens WhatsApp with a gentle reminder of what he is owed, ready to send.
Future<void> sendDebtReminder(BuildContext c, Account a) async {
  final t = debtReminderText(a);
  if (t == null) {
    toast(c, 'لا يوجد له مبلغ عندك يُذكَّر به', bad: true);
    return;
  }
  final ok = await sendWhatsApp(t, phone: a.phone);
  if (!ok && c.mounted) toast(c, 'تعذّر فتح واتساب', bad: true);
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
  bool _searching = false;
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
    final v = await showGlassMenuFrom<String>(bc, const [
      MenuItem('pdf', 'PDF', Icons.picture_as_pdf_rounded),
      MenuItem('csv', 'إكسل', Icons.grid_on_rounded),
      MenuItem('search', 'بحث في الكشف', Icons.manage_search_rounded),
      MenuItem('wa', 'واتساب', Icons.chat_rounded),
      MenuItem('remindwa', 'تذكير بالدَّين (واتساب)', Icons.mark_chat_unread_rounded),
      MenuItem('share', 'مشاركة نصًّا', Icons.ios_share_rounded),
      MenuItem('sms', 'رسالة نصية', Icons.sms_rounded),
      MenuItem('settle', 'إغلاق الرصيد (تصفير)', Icons.done_all_rounded),
      MenuItem('remind', 'تنبيه بموعد السداد', Icons.alarm_add_rounded),
      MenuItem('inst', 'تقسيط المبلغ', Icons.event_repeat_rounded),
      MenuItem('limit', 'سقف الحساب', Icons.speed_rounded),
      MenuItem('confirm', 'مصادقة على الرصيد', Icons.verified_rounded),
      MenuItem('transfer', 'تحويل إلى حساب آخر', Icons.swap_horiz_rounded),
      MenuItem('edit', 'تعديل الحساب', Icons.edit_rounded),
      MenuItem('merge', 'دمج مع حساب آخر', Icons.merge_type_rounded),
      MenuItem('del', 'حذف الحساب', Icons.delete_outline_rounded, kRed),
    ]);
    if (v == null || !mounted) return;
    switch (v) {
      case 'pdf':
        toast(context, 'يُجهَّز الكشف…');
        try {
          await sharePdf(await statementPdf(a, from: _from), 'كشف حساب ${a.name}');
        } catch (_) {
          if (mounted) toast(context, 'تعذّر إنشاء ملف PDF', bad: true);
        }
        break;
      case 'csv':
        await shareStatementCsv(a);
        break;
      case 'search':
        setState(() => _searching = true);
        break;
      case 'wa':
        final sent = await sendWhatsApp(statementText(a), phone: a.phone);
        if (!sent && mounted) toast(context, 'تعذّر فتح واتساب', bad: true);
        break;
      case 'share':
        await shareText(statementText(a), subject: 'كشف حساب ${a.name}');
        break;
      case 'remindwa':
        await sendDebtReminder(context, a);
        break;
      case 'sms':
        await sendSms(statementText(a, last: 6), phone: a.phone);
        break;
      case 'settle':
        if (l.isSettled(a.id)) {
          toast(context, 'الحساب خالص أصلًا');
          break;
        }
        final closeIt = await confirm(context, 'إغلاق الرصيد', 'يُكتب قيد يجعل رصيد ${a.name} صفرًا في كل العملات، ويبقى الكشف كما هو. هل تم السداد؟', yes: 'أغلق الرصيد');
        if (closeIt) {
          l.settle(a.id);
          if (mounted) toast(context, 'صار الحساب خالصًا');
        }
        break;
      case 'remind':
        await addReminderFlow(context, a);
        break;
      case 'inst':
        await addInstalmentsFlow(context, a);
        break;
      case 'limit':
        final t = await askText(context, 'سقف الحساب (${a.cur})',
            initial: a.limit == null ? '' : money(a.limit!).replaceAll(',', ''), hint: 'أعلى مبلغ يكون عنده لك، اتركه فارغًا لإلغائه', type: const TextInputType.numberWithOptions(decimal: true));
        if (t == null) break;
        a.limit = double.tryParse(westDigits(t).replaceAll(',', ''));
        if (a.limit != null && a.limit! <= 0) a.limit = null;
        l.touch();
        if (mounted) toast(context, a.limit == null ? 'أُلغي السقف' : 'السقف: ${money(a.limit!)} ${a.cur}');
        break;
      case 'confirm':
        final b = l.balances(a.id).entries.where((e) => e.value != 0).map((e) => '${balanceWords(e.value)} ${money(e.value.abs())} ${e.key}').join('، ');
        final agreed = await confirm(context, 'مصادقة على الرصيد', 'هل وافق ${a.name} على أن الرصيد: ${b.isEmpty ? 'الحساب خالص' : b}؟\nيُحفظ تاريخ اليوم معه ويظهر في الكشف.',
            yes: 'وافق');
        if (agreed) {
          a.confirmedAt = DateTime.now().millisecondsSinceEpoch;
          a.confirmedText = b.isEmpty ? 'الحساب خالص' : b;
          l.touch();
          if (mounted) toast(context, 'حُفظت المصادقة');
        }
        break;
      case 'transfer':
        await openTransfer(context, from: a);
        break;
      case 'edit':
        await editAccount(context, a);
        break;
      case 'merge':
        final o = await pickAccount(context, except: a.id, title: 'ادمج «${a.name}» في…');
        if (o == null || !mounted) break;
        final mergeIt = await confirm(context, 'دمج الحسابين', 'تنتقل كل قيود «${a.name}» إلى «${o.name}» ويُحذف «${a.name}». لا يمكن التراجع.', yes: 'ادمج', danger: true);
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
              IconButton(
                  tooltip: 'بحث',
                  onPressed: () => setState(() {
                        _searching = !_searching;
                        if (!_searching) _q.clear();
                      }),
                  icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded)),
              Builder(builder: (bc) => IconButton(tooltip: tr('المزيد'), onPressed: () => _menu(bc, a), icon: const Icon(CupertinoIcons.ellipsis_circle))),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 100),
            children: [
              _Hero(a: a),
              _quickRow(a),
              if (_searching)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                  child: TextField(
                    controller: _q,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(hintText: 'ابحث في التفاصيل أو بمبلغ', prefixIcon: Icon(Icons.manage_search_rounded)),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: LensTabs(items: [tr('الكل'), tr('هذا الشهر'), tr('3 أشهر'), tr('هذه السنة')], selected: _period, onChanged: (i) => setState(() => _period = i)),
              ),
              if (curs.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Pills<String?>(
                    scroll: true,
                    values: [null, ...curs],
                    selected: _cur,
                    label: (c) => c ?? 'كل العملات',
                    onChanged: (c) => setState(() => _cur = c),
                  ),
                ),
              if (all.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text('لا حركات بعد.\nاكتب أول قيد من الزرين في الأسفل.',
                      textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.8, fontSize: 15)),
                )
              else if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text('لا شيء في هذه المدة', textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontSize: 15)),
                )
              else
                ..._months(shown),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: Row(children: [
                Expanded(child: SoftButton(label: tr('عنده لي'), icon: CupertinoIcons.arrow_up, color: kGreen, onTap: () => openEntry(context, acc: a, dir: kOwedToMe))),
                const SizedBox(width: 10),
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
          child: Column(children: [
            GlassCircle(i, size: 50, onTap: f, color: c),
            const SizedBox(height: 5),
            Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: mutedOf(context))),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Row(children: [
        b(CupertinoIcons.chat_bubble_2_fill, tr('واتساب'), () async {
          final ok = await sendWhatsApp(statementText(a), phone: a.phone);
          if (!ok && mounted) toast(context, 'تعذّر فتح واتساب', bad: true);
        }, c: const Color(0xFF25A35A)),
        b(Icons.picture_as_pdf_rounded, 'PDF', () async {
          toast(context, 'يُجهَّز الكشف…');
          try {
            await sharePdf(await statementPdf(a, from: _from), 'كشف حساب ${a.name}');
          } catch (_) {
            if (mounted) toast(context, 'تعذّر إنشاء ملف PDF', bad: true);
          }
        }, c: const Color(0xFFD9542B)),
        if (Ledger.I.mainBalance(a).$2 > 0) b(CupertinoIcons.bell_circle_fill, tr('ذكّره'), () => sendDebtReminder(context, a), c: kGoldDeep),
        b(CupertinoIcons.alarm, tr('تنبيه'), () => addReminderFlow(context, a)),
        b(CupertinoIcons.arrow_right_arrow_left, tr('تحويل'), () => openTransfer(context, from: a)),
        if (a.phone.isNotEmpty) b(CupertinoIcons.phone_fill, tr('اتصال'), () => callPhone(a.phone)),
      ]),
    );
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
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: mutedOf(context))),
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
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          color: Theme.of(context).colorScheme.surface,
          boxShadow: dark ? null : const [BoxShadow(color: Color(0x0F000000), blurRadius: 16, offset: Offset(0, 4))],
        ),
        child: Column(children: [
          Row(children: [
            NameCircle(a.name, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                Text('${l.group(a.groupId)?.name ?? ''} • ${l.countOf(a.id)} قيد${a.phone.isNotEmpty ? ' • ${a.phone}' : ''}',
                    style: TextStyle(color: mutedOf(context), fontSize: 12.5, fontWeight: FontWeight.w600)),
              ]),
            ),
            if (a.confirmedAt != null)
              Tooltip(
                message: 'صادق على الرصيد ${dateText(DateTime.fromMillisecondsSinceEpoch(a.confirmedAt!))}',
                child: const Icon(Icons.verified_rounded, color: kGreen),
              ),
          ]),
          const SizedBox(height: 14),
          if (b.isEmpty)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.check_circle_rounded, color: kGreen),
              const SizedBox(width: 6),
              Text('الحساب خالص', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: inkOf(context))),
            ])
          else
            for (final e in b)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(e.value > 0 ? 'عنده لي ' : 'عندي له ', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: e.value > 0 ? kGreen : kRed)),
                  Text(money(e.value.abs()), style: TextStyle(fontSize: e.key == b.first.key ? 30 : 20, fontWeight: FontWeight.w800, color: e.value > 0 ? kGreen : kRed)),
                  Text(' ${e.key}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: mutedOf(context))),
                ]),
              ),
          if (lim != null && lim > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (owed / lim).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: mutedOf(context).withValues(alpha: 0.15),
                color: owed > lim ? kRed : (owed > lim * 0.8 ? kGoldDeep : kGreen),
              ),
            ),
            const SizedBox(height: 4),
            Text('السقف ${money(lim)} ${a.cur}${owed > lim ? ' • تجاوزه' : ''}',
                style: TextStyle(fontSize: 12, color: owed > lim ? kRed : mutedOf(context), fontWeight: FontWeight.w700)),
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
      const MenuItem('edit', 'تعديل', Icons.edit_rounded),
      const MenuItem('copy', 'تكرار القيد اليوم', Icons.copy_all_rounded),
      if (e.photo != null) const MenuItem('photo', 'صورة الإيصال', Icons.image_rounded),
      const MenuItem('text', 'نسخ النص', Icons.content_copy_rounded),
      const MenuItem('del', 'حذف', Icons.delete_outline_rounded, kRed),
    ]);
    if (v == null || !context.mounted) return;
    switch (v) {
      case 'edit':
        openEntry(context, edit: e);
        break;
      case 'copy':
        l.addEntry(acc: e.acc, amount: e.amount, dir: e.dir, cur: e.cur, note: e.note);
        toast(context, 'كُرّر القيد بتاريخ اليوم');
        break;
      case 'photo':
        final b = await Photos.get(e.id);
        if (b != null && context.mounted) showPhoto(context, b);
        break;
      case 'text':
        final d = DateTime.fromMillisecondsSinceEpoch(e.date);
        await Clipboard.setData(ClipboardData(text: '${dateText(d)} ${e.dir > 0 ? 'عنده لي' : 'عندي له'} ${money(e.amount)} ${e.cur}${e.note.isEmpty ? '' : ' - ${e.note}'}'));
        if (context.mounted) toast(context, 'نُسخ');
        break;
      case 'del':
        final ok = await confirm(context, 'حذف القيد', e.link != null ? 'هذا قيد تحويل، وسيُحذف معه القيد المقابل.' : 'هل تريد حذف هذا القيد؟', yes: 'احذف', danger: true);
        if (ok) {
          l.deleteEntry(e);
          if (e.photo != null) Photos.remove(e.id);
          if (context.mounted) toast(context, 'حُذف القيد');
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
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        child: Row(children: [
          Container(
            width: 50,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: c.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text('${d.day}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c, height: 1.1)),
              Text(kMonths[d.month - 1], style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: c)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.note.isEmpty ? (e.dir > 0 ? 'عنده لي' : 'عندي له') : e.note,
                  maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.45)),
              const SizedBox(height: 2),
              Row(children: [
                Text(timeText(d), style: TextStyle(fontSize: 12, color: mutedOf(context), fontWeight: FontWeight.w600)),
                if (e.link != null) ...[const SizedBox(width: 6), Icon(Icons.swap_horiz_rounded, size: 15, color: mutedOf(context))],
                if (e.photo != null) ...[const SizedBox(width: 6), Icon(Icons.image_rounded, size: 15, color: mutedOf(context))],
                const SizedBox(width: 8),
                Flexible(
                  child: Text('الرصيد ${run == 0 ? 'خالص' : '${money(run.abs())} ${run > 0 ? 'لك' : 'عليك'}'}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: mutedOf(context), fontWeight: FontWeight.w600)),
                ),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${e.dir > 0 ? '+' : '−'}${money(e.amount)}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c)),
            Text(e.cur, style: TextStyle(fontSize: 11.5, color: mutedOf(context), fontWeight: FontWeight.w600)),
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
  final ok = await confirm(c, 'حذف ${a.name}', n == 0 ? 'هل تريد حذف هذا الحساب؟' : 'سيُحذف الحساب مع $n قيد فيه، ولا يمكن التراجع. إن أردت إبقاء تاريخه فاختر «إغلاق الحساب» بدل الحذف.',
      yes: 'احذف', danger: true);
  if (!ok) return false;
  for (final e in Ledger.I.entriesOf(a.id)) {
    if (e.photo != null) Photos.remove(e.id);
  }
  Ledger.I.deleteAccount(a.id);
  if (c.mounted) toast(c, 'حُذف الحساب');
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

  void _save() {
    final l = Ledger.I;
    final n = _name.text.trim();
    if (n.isEmpty) {
      toast(context, 'اكتب الاسم', bad: true);
      return;
    }
    final same = l.findByName(n);
    if (same != null && same.id != widget.acc?.id) {
      toast(context, 'يوجد حساب بهذا الاسم', bad: true);
      return;
    }
    if (widget.acc == null) {
      final a = l.addAccount(n, groupId: _group, cur: _cur, phone: _phone.text.trim());
      a.note = _note.text.trim();
      l.touch();
      final nav = Navigator.of(context);
      nav.pop(a);
      nav.push(MaterialPageRoute(builder: (_) => StatementScreen(accId: a.id)));
    } else {
      final a = widget.acc!
        ..name = n
        ..groupId = _group
        ..cur = _cur
        ..phone = _phone.text.trim()
        ..note = _note.text.trim();
      l.touch();
      toast(context, 'حُفظ');
      Navigator.pop(context, a);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(
              child: Container(
                  width: 40, height: 5, decoration: BoxDecoration(color: mutedOf(context).withValues(alpha: 0.4), borderRadius: BorderRadius.circular(3)))),
          const SizedBox(height: 14),
          Text(widget.acc == null ? 'حساب جديد' : 'تعديل الحساب', textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            autofocus: widget.acc == null,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16.5),
            decoration: const InputDecoration(hintText: 'الاسم', prefixIcon: Icon(Icons.person_rounded)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(hintText: 'رقم الجوال (لإرسال الكشف بواتساب)', prefixIcon: Icon(Icons.phone_rounded)),
          ),
          const SizedBox(height: 10),
          TextField(controller: _note, decoration: const InputDecoration(hintText: 'ملاحظة (اختياري)', prefixIcon: Icon(Icons.sticky_note_2_rounded))),
          const SizedBox(height: 16),
          Text('المجموعة', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Pills<String>(values: [for (final g in l.groups) g.id], selected: _group, label: (id) => l.group(id)?.name ?? '', onChanged: (v) => setState(() => _group = v)),
          const SizedBox(height: 16),
          Text('العملة الأساسية للحساب', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Pills<String>(values: l.currencies, selected: _cur, label: (c) => c, onChanged: (v) => setState(() => _cur = v)),
          const SizedBox(height: 22),
          SoftButton(label: widget.acc == null ? 'أنشئ الحساب' : 'حفظ', icon: Icons.check_rounded, onTap: _save),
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
      appBar: AppBar(title: const Text('المجموعات')),
      body: ListenableBuilder(
        listenable: l,
        builder: (context, _) => ListView(padding: const EdgeInsets.only(top: 6, bottom: 40), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 0, 26, 6),
            child: Text('رتّب حساباتك في مجموعات مثل «عام» و«موردين» و«عائلة». اسحب لتغيير الترتيب.',
                style: TextStyle(color: mutedOf(context), height: 1.6, fontSize: 13.5)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(24)),
              clipBehavior: Clip.antiAlias,
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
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
                      leading: const IconSquare(Icons.folder_rounded),
                      title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${l.accounts.where((a) => a.groupId == g.id).length} حساب', style: TextStyle(color: mutedOf(context))),
                      trailing: Builder(
                        builder: (bc) => IconButton(
                          icon: const Icon(Icons.more_horiz_rounded),
                          onPressed: () async {
                            final v = await showGlassMenuFrom<String>(bc, [
                              const MenuItem('rename', 'إعادة التسمية', Icons.edit_rounded),
                              if (l.groups.length > 1) const MenuItem('del', 'حذف المجموعة', Icons.delete_outline_rounded, kRed),
                            ]);
                            if (!context.mounted) return;
                            if (v == 'rename') {
                              final n = await askText(context, 'اسم المجموعة', initial: g.name);
                              if (n != null && n.isNotEmpty) {
                                g.name = n;
                                l.touch();
                              }
                            } else if (v == 'del') {
                              final other = l.groups.firstWhere((x) => x.id != g.id);
                              final ok = await confirm(context, 'حذف «${g.name}»', 'تنتقل حساباتها إلى «${other.name}» ولا يُحذف منها شيء.', yes: 'احذف', danger: true);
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
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SoftButton(
              label: 'مجموعة جديدة',
              icon: Icons.create_new_folder_rounded,
              soft: true,
              onTap: () async {
                final n = await askText(context, 'مجموعة جديدة', hint: 'مثل: موردين، عائلة، عمال');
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
