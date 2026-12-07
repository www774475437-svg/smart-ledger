import 'package:flutter/material.dart';

import '../data/ledger.dart';
import 'entry.dart';
import 'kit.dart';
import 'statement.dart';

/// Asks for the day (and a word) of a reminder to collect or to pay.
Future<void> addReminderFlow(BuildContext c, Account? acc) async {
  final l = Ledger.I;
  final a = acc ?? await pickAccount(c, title: 'تنبيه لأي حساب؟');
  if (a == null || !c.mounted) return;
  final now = DateTime.now();
  final d = await showDatePicker(
    context: c,
    initialDate: now.add(const Duration(days: 7)),
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 10),
    helpText: 'موعد التنبيه',
  );
  if (d == null || !c.mounted) return;
  final b = l.mainBalance(a);
  final note = await askText(c, 'ملاحظة التنبيه',
      initial: b.$2 == 0 ? '' : (b.$2 > 0 ? 'تحصيل ${money(b.$2)} ${b.$1}' : 'سداد ${money(-b.$2)} ${b.$1}'), hint: 'مثل: موعد سداد القسط');
  if (note == null) return;
  l.addReminder(a.id, DateTime(d.year, d.month, d.day, 9), note);
  if (c.mounted) toast(c, 'حُفظ التنبيه ليوم ${dateText(d)}');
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
                PageHead(title: 'التنبيهات', actions: [
                  IconButton(tooltip: 'تنبيه جديد', onPressed: () => addReminderFlow(context, null), icon: const Icon(Icons.alarm_add_rounded)),
                ]),
                if (open.isEmpty && quiet.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(30, 50, 30, 20),
                    child: Column(children: [
                      Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: kGold.withValues(alpha: 0.14)),
                        child: Icon(Icons.notifications_none_rounded, size: 46, color: toneOf(context)),
                      ),
                      const SizedBox(height: 16),
                      const Text('لا تنبيهات', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Text('ضع تنبيهًا بموعد تحصيل أو سداد من كشف أي حساب،\nأو من الزر في الأعلى.',
                          textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.7)),
                    ]),
                  ),
                if (late.isNotEmpty) GroupCard(title: 'فات موعدها', children: [for (final r in late) _RemRow(r, tone: kRed)]),
                if (now0.isNotEmpty) GroupCard(title: 'اليوم', children: [for (final r in now0) _RemRow(r, tone: kGoldDeep)]),
                if (next.isNotEmpty) GroupCard(title: 'القادمة', children: [for (final r in next) _RemRow(r)]),
                if (quiet.isNotEmpty)
                  GroupCard(
                    title: 'لك عندهم مبالغ ولم يتحركوا منذ شهر',
                    children: [
                      for (final a in quiet.take(12))
                        ListTile(
                          leading: NameCircle(a.name, size: 40),
                          title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('آخر حركة ${agoText(l.lastMove(a.id))}', style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('${money(l.mainBalance(a).$2)} ${l.mainBalance(a).$1}', style: const TextStyle(color: kGreen, fontWeight: FontWeight.w800)),
                            IconButton(tooltip: 'ضع تنبيهًا', onPressed: () => addReminderFlow(context, a), icon: Icon(Icons.alarm_add_rounded, color: toneOf(context))),
                          ]),
                          onTap: () => openStatement(context, a),
                        ),
                    ],
                  ),
                if (done.isNotEmpty)
                  GroupCard(
                    title: 'تمّت',
                    action: TextButton(
                      onPressed: () {
                        l.reminders.removeWhere((r) => r.done);
                        l.touch();
                      },
                      child: const Text('امسحها'),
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
            if (r.done) toast(context, 'أحسنت، تمّ');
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
            style: TextStyle(fontWeight: FontWeight.w800, decoration: r.done ? TextDecoration.lineThrough : null, color: r.done ? mutedOf(context) : null)),
        subtitle: Text('${dateText(d)}${r.note.isEmpty ? '' : ' • ${r.note}'}',
            maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: tone ?? mutedOf(context), fontSize: 12.5, fontWeight: FontWeight.w600)),
        trailing: b.$2 == 0
            ? Text('خالص', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700))
            : Text('${money(b.$2.abs())} ${b.$1}', style: TextStyle(color: b.$2 > 0 ? kGreen : kRed, fontWeight: FontWeight.w800)),
      ),
    );
  }
}
