import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'kit.dart';

const kCashOut = ['إيجار', 'كهرباء', 'ماء', 'رواتب', 'بضاعة', 'مواصلات', 'طعام', 'إنترنت وهاتف', 'أخرى'];
const kCashIn = ['مبيعات', 'راتب', 'سداد دين', 'أخرى'];

/// Reads a line said as he speaks («دفعت 530 دولار إيجار المحل»): in or out, how much, the
/// currency, the kind, and what is left as the note. Null when no amount is in it.
CashLine? readCash(String text) {
  final t = westDigits(text.trim());
  final m = RegExp(r'[0-9][0-9,]*(\.[0-9]+)?').firstMatch(t);
  if (m == null) return null;
  final amount = double.tryParse(m.group(0)!.replaceAll(',', ''));
  if (amount == null || amount <= 0) return null;
  final low = normName(t);
  bool has(List<String> ws) => ws.any((w) => low.contains(normName(w)));
  final income = has(['استلمت', 'دخل', 'بعت', 'قبضت', 'راتب', 'وصلني', 'مبيعات', 'received', 'got', 'sold', 'salary', 'income']) &&
      !has(['دفعت', 'صرفت', 'اشتريت', 'paid', 'spent', 'bought']);
  var cur = Ledger.I.defaultCur;
  for (final c in Ledger.I.currencies) {
    if (low.contains(normName(c)) || low.contains(normName(curName(c)))) cur = c;
  }
  var cat = '';
  for (final c in [...(income ? kCashIn : kCashOut), ...Ledger.I.cashCats]) {
    if (c != 'أخرى' && (low.contains(normName(c)) || low.contains(normName(tr(c))))) cat = c;
  }
  if (cat.isEmpty && has(['ايجار', 'rent'])) cat = 'إيجار';
  var note = t.replaceFirst(m.group(0)!, ' ');
  for (final w in ['دفعت', 'صرفت', 'اشتريت', 'استلمت', 'قبضت', 'بعت', 'وصلني', cur, curName(cur)]) {
    note = note.replaceAll(w, ' ');
  }
  note = note.replaceAll(RegExp(r'\s+'), ' ').trim();
  return CashLine(id: newId(), date: DateTime.now().millisecondsSinceEpoch, amount: amount, income: income, cur: cur, cat: cat.isEmpty ? 'أخرى' : cat, note: note);
}

/// «الصندوق»: what came in and what went out, month by month; apart from people's accounts.
class CashScreen extends StatefulWidget {
  const CashScreen({super.key});
  @override
  State<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends State<CashScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _cur;
  Ledger get l => Ledger.I;

  static const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

  Future<void> _quick() async {
    final t = await askText(context, tr('اكتب كما تتكلم'), hint: tr('مثل: دفعت 530 دولار إيجار المحل'));
    if (t == null || t.trim().isEmpty || !mounted) return;
    final c = readCash(t);
    if (c == null) {
      toast(context, tr('اكتب المبلغ بالأرقام'), bad: true);
      return;
    }
    await editCash(context, c, isNew: true);
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    var y = _month.year;
    final v = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (bc) => StatefulBuilder(
        builder: (bc, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(onPressed: () => set(() => y--), icon: Icon(uiRtl ? CupertinoIcons.chevron_right : CupertinoIcons.chevron_left)),
                Text('$y', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                IconButton(onPressed: y >= now.year ? null : () => set(() => y++), icon: Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right)),
              ]),
              const SizedBox(height: 8),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.3,
                children: [
                  for (var m = 1; m <= 12; m++)
                    Builder(builder: (_) {
                      final on = y == _month.year && m == _month.month;
                      final later = y == now.year && m > now.month;
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: later ? null : () => Navigator.pop(bc, DateTime(y, m)),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: on ? kGold.withValues(alpha: 0.25) : kGold.withValues(alpha: 0.06),
                            border: Border.all(color: on ? kGold : kGold.withValues(alpha: 0.2), width: on ? 1.6 : 1),
                          ),
                          child: Text(tr(_months[m - 1]), style: TextStyle(fontWeight: FontWeight.w800, color: later ? mutedOf(bc).withValues(alpha: 0.5) : null)),
                        ),
                      );
                    }),
                ],
              ),
              const SizedBox(height: 10),
              TextButton(onPressed: () => Navigator.pop(bc, DateTime(now.year, now.month)), child: Text(tr('هذا الشهر'), style: const TextStyle(fontWeight: FontWeight.w800))),
            ]),
          ),
        ),
      ),
    );
    if (v != null && mounted) setState(() => _month = v);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: l,
          builder: (context, _) {
            final curs = l.cash.map((e) => e.cur).toSet().toList();
            if (_cur == null || !(curs.contains(_cur) || _cur == l.defaultCur)) _cur = curs.contains(l.defaultCur) || curs.isEmpty ? l.defaultCur : curs.first;
            final from = _month.millisecondsSinceEpoch, to = DateTime(_month.year, _month.month + 1).millisecondsSinceEpoch;
            final pf = DateTime(_month.year, _month.month - 1).millisecondsSinceEpoch;
            final mine = l.cash.where((c) => c.cur == _cur && c.date >= from && c.date < to).toList()..sort((a, b) => b.date.compareTo(a.date));
            double sum(Iterable<CashLine> x, bool inc) => x.where((c) => c.income == inc).fold(0.0, (s, c) => s + c.amount);
            final inn = sum(mine, true), out = sum(mine, false);
            final prev = l.cash.where((c) => c.cur == _cur && c.date >= pf && c.date < from);
            final pOut = sum(prev, false);
            final cats = <String, double>{};
            for (final c in mine.where((c) => !c.income)) {
              cats[c.cat] = (cats[c.cat] ?? 0) + c.amount;
            }
            final catList = cats.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
            final muted = mutedOf(context);
            final now = DateTime.now();
            final isNow = _month.year == now.year && _month.month == now.month;

            Widget fig(String k, double v, Color c) => Expanded(
                  child: Column(children: [
                    Text(k, style: TextStyle(color: muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(money(v), style: TextStyle(color: c, fontSize: 21, fontWeight: FontWeight.w800))),
                  ]),
                );

            final days = <String, List<CashLine>>{};
            for (final c in mine) {
              days.putIfAbsent(dateText(DateTime.fromMillisecondsSinceEpoch(c.date)), () => []).add(c);
            }

            return ListView(
              padding: EdgeInsets.only(bottom: barRoom(context)),
              children: [
                PageHead(title: tr('الصندوق'), actions: [
                  IconButton(tooltip: tr('اكتب كما تتكلم'), icon: const Icon(Icons.lightbulb_outline_rounded), onPressed: _quick),
                ]),
                // the month, with a step to either side
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(
                        onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                        icon: Icon(uiRtl ? CupertinoIcons.chevron_right : CupertinoIcons.chevron_left, size: 20)),
                    // pressing the month opens every month and year to go to
                    InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: _pickMonth,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: kGold.withValues(alpha: 0.12), border: Border.all(color: kGold.withValues(alpha: 0.35))),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(CupertinoIcons.calendar, size: 18, color: toneOf(context)),
                          const SizedBox(width: 8),
                          Text('${tr(_months[_month.month - 1])} ${_month.year}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(width: 4),
                          Icon(CupertinoIcons.chevron_down, size: 13, color: mutedOf(context)),
                        ]),
                      ),
                    ),
                    IconButton(
                        onPressed: isNow ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                        icon: Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right, size: 20)),
                  ]),
                ),
                if (curs.length > 1)
                  Pills<String>(scroll: true, values: curs, selected: _cur!, label: curName, onChanged: (c) => setState(() => _cur = c)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: Glass(
                    radius: 28,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
                      child: Column(children: [
                        Row(children: [
                          fig(tr('دخل'), inn, kGreen),
                          fig(tr('مصروف'), out, kRed),
                          fig(tr('الباقي'), inn - out, inn - out >= 0 ? toneOf(context) : kRed),
                        ]),
                        const SizedBox(height: 4),
                        Text(curName(_cur!), style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700)),
                        if (pOut > 0 && out > 0) ...[
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                                value: (out / (out > pOut ? out : pOut)).clamp(0.0, 1.0), minHeight: 7, color: out > pOut ? kRed : kGreen, backgroundColor: muted.withValues(alpha: 0.18)),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            out > pOut ? tr('صرفتَ أكثر من الشهر الماضي بـ {0}', [money(out - pOut)]) : tr('صرفتَ أقل من الشهر الماضي بـ {0}', [money(pOut - out)]),
                            style: TextStyle(color: muted, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ]),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Row(children: [
                    Expanded(
                        child: SoftButton(
                            label: tr('دخل'),
                            icon: CupertinoIcons.arrow_down_circle_fill,
                            color: kGreen,
                            onTap: () => editCash(context, CashLine(id: newId(), date: DateTime.now().millisecondsSinceEpoch, amount: 0, income: true, cur: _cur!, cat: 'مبيعات'), isNew: true))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: SoftButton(
                            label: tr('مصروف'),
                            icon: CupertinoIcons.arrow_up_circle_fill,
                            color: kRed,
                            onTap: () => editCash(context, CashLine(id: newId(), date: DateTime.now().millisecondsSinceEpoch, amount: 0, income: false, cur: _cur!, cat: 'أخرى'), isNew: true))),
                  ]),
                ),
                if (catList.isNotEmpty)
                  GroupCard(title: tr('أين ذهب المال'), children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                      child: Column(children: [
                        for (final e in catList.take(6))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: Row(children: [
                              SizedBox(width: 92, child: Text(tr(e.key), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(value: out <= 0 ? 0 : e.value / out, minHeight: 9, color: kGoldDeep, backgroundColor: muted.withValues(alpha: 0.15)),
                                ),
                              ),
                              SizedBox(
                                  width: 46,
                                  child: Text('${out <= 0 ? 0 : (e.value * 100 / out).round()}%',
                                      textAlign: TextAlign.end, style: TextStyle(color: muted, fontWeight: FontWeight.w800, fontSize: 12.5))),
                            ]),
                          ),
                      ]),
                    ),
                  ]),
                if (mine.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(36),
                    child: Text(tr('لا شيء في هذا الشهر بعد.\nسجّل دخلك ومصاريفك من الزرّين، وهي منفصلة عن حسابات الناس.'),
                        textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.8, fontSize: 14.5)),
                  )
                else
                  for (final d in days.entries)
                    GroupCard(title: d.key, children: [
                      for (final c in d.value)
                        GroupTile(
                          icon: c.income ? CupertinoIcons.arrow_down_circle_fill : CupertinoIcons.arrow_up_circle_fill,
                          color: c.income ? kGreen : kRed,
                          title: c.note.isEmpty ? tr(c.cat) : c.note,
                          subtitle: c.note.isEmpty ? null : tr(c.cat),
                          trailing: Text('${c.income ? '+' : '−'}${money(c.amount)}', style: TextStyle(color: c.income ? kGreen : kRed, fontWeight: FontWeight.w800, fontSize: 15.5)),
                          onTap: () => editCash(context, c),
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

/// Writes or changes one line of the box.
Future<void> editCash(BuildContext context, CashLine c, {bool isNew = false}) async {
  final l = Ledger.I;
  final amount = TextEditingController(text: c.amount > 0 ? money(c.amount).replaceAll(',', '') : '');
  final note = TextEditingController(text: c.note);
  var income = c.income, cur = c.cur, cat = c.cat, date = DateTime.fromMillisecondsSinceEpoch(c.date);
  final v = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => StatefulBuilder(builder: (bc, set) {
      final cats = [...(income ? kCashIn : kCashOut), ...l.cashCats.where((x) => !(income ? kCashIn : kCashOut).contains(x))];
      if (!cats.contains(cat)) cat = cats.last;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LensTabs(items: [tr('مصروف'), tr('دخل')], selected: income ? 1 : 0, onChanged: (i) => set(() => income = i == 1)),
              const SizedBox(height: 14),
              TextField(
                controller: amount,
                autofocus: isNew && c.amount <= 0,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: income ? kGreen : kRed),
                decoration: InputDecoration(hintText: '0', suffixText: curName(cur)),
              ),
              if (l.currencies.length > 1) ...[
                const SizedBox(height: 8),
                Pills<String>(scroll: true, values: l.currencies, selected: cur, label: curName, onChanged: (x) => set(() => cur = x)),
              ],
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final x in cats)
                  ChoiceChip(label: Text(tr(x)), selected: cat == x, onSelected: (_) => set(() => cat = x)),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('نوع جديد')),
                  onPressed: () async {
                    final n = await askText(bc, tr('نوع جديد'), hint: tr('مثل: صيانة'));
                    if (n == null || n.trim().isEmpty) return;
                    if (!l.cashCats.contains(n.trim())) l.cashCats.add(n.trim());
                    set(() => cat = n.trim());
                  },
                ),
              ]),
              const SizedBox(height: 12),
              TextField(controller: note, decoration: InputDecoration(hintText: tr('ملاحظة (اختياري)'))),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  icon: const Icon(CupertinoIcons.calendar, size: 18),
                  label: Text(dateText(date)),
                  onPressed: () async {
                    final d = await showDatePicker(context: bc, initialDate: date, firstDate: DateTime(2015), lastDate: DateTime.now().add(const Duration(days: 1)));
                    if (d != null) set(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute));
                  },
                ),
              ),
              const SizedBox(height: 6),
              Row(children: [
                if (!isNew) ...[
                  Expanded(child: SoftButton(label: tr('حذف'), color: kRed, onTap: () => Navigator.pop(bc, 'del'))),
                  const SizedBox(width: 10),
                ],
                Expanded(flex: 2, child: SoftButton(label: tr('حفظ'), onTap: () => Navigator.pop(bc, 'save'))),
              ]),
            ]),
          ),
        ),
      );
    }),
  );
  if (v == null || !context.mounted) return;
  if (v == 'del') {
    l.cash.removeWhere((x) => x.id == c.id);
    l.touch();
    return;
  }
  final a = double.tryParse(westDigits(amount.text.trim()).replaceAll(',', ''));
  if (a == null || a <= 0) {
    toast(context, tr('اكتب المبلغ بالأرقام'), bad: true);
    return;
  }
  c
    ..amount = a
    ..income = income
    ..cur = cur
    ..cat = cat
    ..note = note.text.trim()
    ..date = date.millisecondsSinceEpoch;
  if (!l.cash.any((x) => x.id == c.id)) l.cash.add(c);
  l.touch();
  if (isNew) toast(context, income ? tr('سُجّل الدخل') : tr('سُجّل المصروف'));
}
