import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/ledger.dart';
import 'entry.dart';
import '../l10n/tr.dart';
import 'kit.dart';
import 'perks_ui.dart';
import '../services/plus.dart';
import 'plus_screen.dart';
import 'statement.dart';
import 'extras.dart';
import 'links_ui.dart';
import '../services/links.dart';

/// Asks for the day (and a word) of a reminder to collect or to pay.
Future<void> addReminderFlow(BuildContext c, Account? acc) async {
  final l = Ledger.I;
  if (!await mayRemind(c) || !c.mounted) return;
  final a = acc ?? await pickAccount(c, title: tr('تنبيه لأي حساب؟'));
  if (a == null || !c.mounted) return;
  final now = DateTime.now();
  final d = await showDatePicker(
    context: c,
    initialDate: now.add(const Duration(days: 7)),
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 10),
    helpText: tr('موعد التنبيه'),
  );
  if (d == null || !c.mounted) return;
  final b = l.mainBalance(a);
  final note = await askText(c, tr('ملاحظة التنبيه'),
      initial: b.$2 == 0 ? '' : (b.$2 > 0 ? tr('تحصيل {0} {1}', [money(b.$2), b.$1]) : tr('سداد {0} {1}', [money(-b.$2), b.$1])), hint: tr('مثل: موعد سداد القسط'));
  if (note == null) return;
  l.addReminder(a.id, DateTime(d.year, d.month, d.day, 9), note);
  Plus.I.used('remind');
  if (c.mounted) toast(c, tr('حُفظ التنبيه ليوم {0}', [dateText(d)]));
}

/// «التنبيهات»: what is due (late first, then today, then what is coming), and the accounts that
/// have been owing for long without a reminder.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: l,
          builder: (context, _) {
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
            final tomorrow = today + 86400000;
            final open = l.reminders.where((r) => !r.done && l.account(r.acc) != null).toList()..sort((a, b) => a.date.compareTo(b.date));
            final late = open.where((r) => r.date < today).toList();
            final now0 = open.where((r) => r.date >= today && r.date < tomorrow).toList();
            final next = open.where((r) => r.date >= tomorrow).toList();
            final done = l.reminders.where((r) => r.done && l.account(r.acc) != null).toList()..sort((a, b) => b.date.compareTo(a.date));
            final withRem = {for (final r in open) r.acc};
            final quiet = l.accounts
                .where((a) => !a.archived && !withRem.contains(a.id) && l.mainBalance(a).$2 > 0 && now.millisecondsSinceEpoch - l.lastMove(a.id) > 30 * 86400000)
                .toList()
              ..sort((a, b) => l.lastMove(a.id).compareTo(l.lastMove(b.id)));
            return ListView(
              padding: EdgeInsets.only(bottom: barRoom(context)),
              children: [
                PageHead(title: tr('التنبيهات'), actions: [
                  IconButton(
                      tooltip: tr('تقويم المواعيد'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DuesCalendarScreen())),
                      icon: const Icon(CupertinoIcons.calendar)),
                  IconButton(tooltip: tr('تقسيط'), onPressed: () => addInstalmentsFlow(context, null), icon: const Icon(Icons.event_repeat_rounded)),
                  IconButton(tooltip: tr('تنبيه جديد'), onPressed: () => addReminderFlow(context, null), icon: const Icon(Icons.alarm_add_rounded)),
                ]),
                const DueSendsCard(),
                const LinksAlerts(),
                if (Ledger.I.shop) const WeekCard(),
                if (open.isEmpty && quiet.isEmpty && Links.I.items.isEmpty)
                  Padding(
                    padding: EdgeInsets.fromLTRB(30, 50, 30, 20),
                    child: Column(children: [
                      Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: kGold.withValues(alpha: 0.14)),
                        child: Icon(Icons.notifications_none_rounded, size: 46, color: toneOf(context)),
                      ),
                      SizedBox(height: 16),
                      Text(tr('لا تنبيهات'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                      SizedBox(height: 8),
                      Text(tr('ضع تنبيهًا بموعد تحصيل أو سداد من كشف أي حساب،\nأو من الزر في الأعلى.'),
                          textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.7)),
                    ]),
                  ),
                if (late.isNotEmpty) GroupCard(title: tr('فات موعدها'), children: [for (final r in late) _RemRow(r, tone: kRed)]),
                if (now0.isNotEmpty) GroupCard(title: tr('اليوم'), children: [for (final r in now0) _RemRow(r, tone: kGoldDeep)]),
                if (next.isNotEmpty) GroupCard(title: tr('القادمة'), children: [for (final r in next) _RemRow(r)]),
                if (quiet.isNotEmpty)
                  GroupCard(
                    title: tr('لك عندهم مبالغ ولم يتحركوا منذ شهر'),
                    children: [
                      for (final a in quiet.take(12))
                        ListTile(
                          leading: NameCircle(a.name, size: 40),
                          title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(tr('آخر حركة {0}', [agoText(l.lastMove(a.id))]), style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('${money(l.mainBalance(a).$2)} ${curName(l.mainBalance(a).$1)}', style: const TextStyle(color: kGreen, fontWeight: FontWeight.w700)),
                            IconButton(tooltip: tr('ضع تنبيهًا'), onPressed: () => addReminderFlow(context, a), icon: Icon(Icons.alarm_add_rounded, color: toneOf(context))),
                          ]),
                          onTap: () => openStatement(context, a),
                        ),
                    ],
                  ),
                if (done.isNotEmpty)
                  GroupCard(
                    title: tr('تمّت'),
                    action: TextButton(
                      onPressed: () {
                        l.reminders.removeWhere((r) => r.done);
                        l.touch();
                      },
                      child: Text(tr('امسحها')),
                    ),
                    children: [for (final r in done.take(20)) _RemRow(r)],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RemRow extends StatelessWidget {
  final Reminder r;
  final Color? tone;
  const _RemRow(this.r, {this.tone});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final a = l.account(r.acc)!;
    final d = DateTime.fromMillisecondsSinceEpoch(r.date);
    final b = l.mainBalance(a);
    return Dismissible(
      key: ValueKey(r.id),
      background: Container(color: kRed, alignment: AlignmentDirectional.centerStart, padding: const EdgeInsets.symmetric(horizontal: 20), child: const Icon(Icons.delete_rounded, color: Colors.white)),
      direction: DismissDirection.startToEnd,
      onDismissed: (_) => l.deleteReminder(r.id),
      child: ListTile(
        onTap: () => openStatement(context, a),
        leading: GestureDetector(
          onTap: () {
            r.done = !r.done;
            l.touch();
            if (r.done) toast(context, tr('أحسنت، تمّ'));
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: r.done ? kGreen : Colors.transparent,
              border: Border.all(color: r.done ? kGreen : (tone ?? mutedOf(context)), width: 2),
            ),
            child: r.done ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
          ),
        ),
        title: Text(a.name,
            style: TextStyle(fontWeight: FontWeight.w700, decoration: r.done ? TextDecoration.lineThrough : null, color: r.done ? mutedOf(context) : null)),
        subtitle: Text('${dateText(d)}${r.note.isEmpty ? '' : ' • ${r.note}'}${r.amount == null ? '' : ' • ${money(r.amount!)} ${curName(r.cur ?? '')}'}',
            maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: tone ?? mutedOf(context), fontSize: 12.5, fontWeight: FontWeight.w500)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          b.$2 == 0
              ? Text(tr('خالص'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600))
              : Text('${money(b.$2.abs())} ${curName(b.$1)}', style: TextStyle(color: b.$2 > 0 ? kGreen : kRed, fontWeight: FontWeight.w700)),
          if (!r.done && r.amount != null)
            TextButton(
              onPressed: () async {
                final ok = await confirm(context, tr('سُدّد القسط؟'), tr('يُكتب في حساب {0} سداد {1} {2}.', [a.name, money(r.amount!), r.cur ?? '']), yes: tr('سُدّد'));
                if (ok) {
                  l.payInstalment(r);
                  if (context.mounted) toast(context, tr('سُجّل سداد القسط'));
                }
              },
              child: Text(tr('سُدّد')),
            ),
          if (!r.done && b.$2 > 0 && r.amount == null)
            IconButton(
              tooltip: tr('ذكّره بواتساب'),
              onPressed: () => sendDebtReminder(context, a),
              icon: const Icon(Icons.mark_chat_unread_rounded, color: kGoldDeep),
            ),
        ]),
      ),
    );
  }
}

// ───────────────────────── instalments ─────────────────────────

/// Splits what is owed into monthly instalments, each with its own reminder.
Future<void> addInstalmentsFlow(BuildContext c, Account? acc) async {
  if (!await mayRemind(c) || !c.mounted) return;
  final a = acc ?? await pickAccount(c, title: tr('تقسيط حساب من؟'));
  if (a == null || !c.mounted) return;
  await showModalBottomSheet<void>(context: c, isScrollControlled: true, useSafeArea: true, builder: (_) => _InstalmentSheet(a));
}

class _InstalmentSheet extends StatefulWidget {
  final Account a;
  const _InstalmentSheet(this.a);
  @override
  State<_InstalmentSheet> createState() => _InstalmentSheetState();
}

class _InstalmentSheetState extends State<_InstalmentSheet> {
  late final Ledger l = Ledger.I;
  late String _cur = l.mainBalance(widget.a).$1;
  late final _total = TextEditingController(text: () {
    final v = l.mainBalance(widget.a).$2.abs();
    return v == 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());
  }());
  int _count = 6;
  int _every = 1;
  late DateTime _first = () {
    final n = DateTime.now();
    return DateTime(n.year, n.month + 1, n.day);
  }();

  @override
  void initState() {
    super.initState();
    _total.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _total.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = double.tryParse(westDigits(_total.text).replaceAll(',', '')) ?? 0;
    final bal = l.balances(widget.a.id)[_cur] ?? 0;
    // he is owed: each instalment paid lowers what the other owes; he owes: each one he pays
    final payDir = bal >= 0 ? kIOwe : kOwedToMe;
    final each = _count == 0 ? 0.0 : total / _count;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(18, 10, 18, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: mutedOf(context).withValues(alpha: 0.4), borderRadius: BorderRadius.circular(3)))),
          SizedBox(height: 14),
          Text(tr('تقسيط حساب {0}', [widget.a.name]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text(bal >= 0 ? tr('أقساط يسدّدها لك، ويذكّرك الدفتر بكل قسط في موعده.') : tr('أقساط تسدّدها أنت له، ويذكّرك الدفتر بكل قسط في موعده.'),
              textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontSize: 13.5)),
          SizedBox(height: 14),
          TextField(
            controller: _total,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: toneOf(context)),
            decoration: InputDecoration(hintText: tr('المبلغ كله')),
          ),
          SizedBox(height: 10),
          Pills<String>(values: l.currencies, selected: _cur, label: curName, onChanged: (c) => setState(() => _cur = c)),
          SizedBox(height: 16),
          Text(tr('عدد الأقساط'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
          SizedBox(height: 8),
          Pills<int>(values: const [2, 3, 4, 5, 6, 8, 10, 12, 24], selected: _count, label: (n) => '$n', onChanged: (n) => setState(() => _count = n)),
          SizedBox(height: 16),
          Text(tr('كل'), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
          SizedBox(height: 8),
          LensTabs(items: [tr('شهر'), tr('شهرين'), tr('3 أشهر')], selected: _every - 1, onChanged: (i) => setState(() => _every = i + 1)),
          SizedBox(height: 12),
          Material(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              leading: Icon(Icons.calendar_month_rounded, color: toneOf(context)),
              title: Text(tr('موعد القسط الأول'), style: TextStyle(fontWeight: FontWeight.w600)),
              trailing: Text(dateText(_first), style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _first, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (d != null) setState(() => _first = d);
              },
            ),
          ),
          if (total > 0) ...[
            SizedBox(height: 14),
            Container(
              padding: EdgeInsets.all(14),
              decoration: BoxDecoration(color: kGold.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
              child: Text(
                tr('{0} أقساط، كل قسط {1} {2}\nمن {3} إلى {4}', [_count, money(each), _cur, dateText(_first), dateText(DateTime(_first.year, _first.month + (_count - 1) * _every, _first.day))]),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700, height: 1.7),
              ),
            ),
          ],
          SizedBox(height: 18),
          SoftButton(
            label: tr('أنشئ الأقساط'),
            icon: Icons.event_repeat_rounded,
            onTap: total <= 0
                ? null
                : () {
                    l.addInstalments(acc: widget.a.id, total: total, count: _count, first: _first, cur: _cur, payDir: payDir, months: _every);
                    toast(context, tr('أُنشئت {0} أقساط، تجدها في «التنبيهات»', [_count]));
                    Navigator.pop(context);
                  },
          ),
        ]),
      ),
    );
  }
}
