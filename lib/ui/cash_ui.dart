import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'entry.dart' show openQuick, pickAccount;
import 'about.dart';
import 'kit.dart';
import 'plus_screen.dart' show mayWrite;
import 'statement.dart' show openStatement;
import 'welcome.dart' show DonutPainter, kSpendColors;
import 'extras.dart';

// The kinds, for a person and for a shop. Old lines keep whatever kind they were written with.
const kCashOut = ['طعام وشراب', 'فواتير', 'تسوّق', 'صحة', 'مواصلات', 'بيت', 'عائلة', 'تعليم', 'ترفيه', 'إيجار', 'أخرى'];
const kCashIn = ['راتب', 'عمل حر', 'هدية', 'سداد دين', 'أخرى'];
const kShopOut = ['بضاعة', 'إيجار', 'رواتب', 'كهرباء', 'ماء', 'إنترنت وهاتف', 'صيانة', 'نقل', 'ضرائب ورسوم', 'أخرى'];
const kShopIn = ['مبيعات', 'سداد دين', 'أخرى'];

List<String> cashKinds(bool income) => income ? (Ledger.I.shop ? kShopIn : kCashIn) : (Ledger.I.shop ? kShopOut : kCashOut);

const _kKindIcons = <String, IconData>{
  'طعام وشراب': Icons.restaurant_rounded,
  'طعام': Icons.restaurant_rounded,
  'فواتير': CupertinoIcons.doc_text_fill,
  'تسوّق': CupertinoIcons.bag_fill,
  'صحة': CupertinoIcons.heart_fill,
  'مواصلات': CupertinoIcons.car_fill,
  'بيت': CupertinoIcons.house_fill,
  'عائلة': CupertinoIcons.person_2_fill,
  'تعليم': CupertinoIcons.book_fill,
  'ترفيه': CupertinoIcons.game_controller_solid,
  'إيجار': CupertinoIcons.building_2_fill,
  'بضاعة': CupertinoIcons.cube_box_fill,
  'رواتب': CupertinoIcons.person_3_fill,
  'كهرباء': CupertinoIcons.bolt_fill,
  'ماء': CupertinoIcons.drop_fill,
  'إنترنت وهاتف': CupertinoIcons.wifi,
  'صيانة': CupertinoIcons.wrench_fill,
  'نقل': CupertinoIcons.car_detailed,
  'ضرائب ورسوم': CupertinoIcons.percent,
  'مبيعات': CupertinoIcons.cart_fill,
  'راتب': CupertinoIcons.briefcase_fill,
  'عمل حر': CupertinoIcons.hammer_fill,
  'هدية': CupertinoIcons.gift_fill,
  'سداد دين': CupertinoIcons.arrow_down_left_circle_fill,
  'تحويل': CupertinoIcons.arrow_right_arrow_left,
};

IconData kindIcon(String k) => _kKindIcons[k] ?? CupertinoIcons.circle_grid_3x3_fill;

/// Each kind keeps one colour everywhere, warm and set apart from the others of its list.
const _kKindColors = <String, int>{
  'طعام وشراب': 0xFF34C759,
  'طعام': 0xFF34C759,
  'فواتير': 0xFF007AFF,
  'تسوّق': 0xFFFF9500,
  'صحة': 0xFFFF2D55,
  'مواصلات': 0xFFAF52DE,
  'بيت': 0xFF30B0C7,
  'عائلة': 0xFF5856D6,
  'تعليم': 0xFF32ADE6,
  'ترفيه': 0xFFFFCC00,
  'إيجار': 0xFFFF9500,
  'بضاعة': 0xFF007AFF,
  'رواتب': 0xFF34C759,
  'كهرباء': 0xFFFFCC00,
  'ماء': 0xFF32ADE6,
  'إنترنت وهاتف': 0xFF5856D6,
  'صيانة': 0xFFFF2D55,
  'نقل': 0xFF30B0C7,
  'ضرائب ورسوم': 0xFFAF52DE,
  'أخرى': 0xFF8E8E93,
};

Color kindColor(String k) {
  final c = _kKindColors[k];
  if (c != null) return Color(c);
  var h = 0;
  for (final u in k.codeUnits) {
    h = (h * 31 + u) & 0x7fffffff;
  }
  return kSpendColors[h % kSpendColors.length];
}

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
  for (final c in [...cashKinds(income), ...(income ? kCashIn : kCashOut), ...Ledger.I.cashCats]) {
    if (c != 'أخرى' && (low.contains(normName(c)) || low.contains(normName(tr(c))))) cat = c;
  }
  if (cat.isEmpty && has(['ايجار', 'rent'])) cat = 'إيجار';
  if (cat.isEmpty && has(['اكل', 'غداء', 'عشاء', 'فطور', 'قهوة', 'مطعم', 'food', 'lunch', 'dinner', 'coffee'])) cat = 'طعام وشراب';
  var note = t.replaceFirst(m.group(0)!, ' ');
  for (final w in ['دفعت', 'صرفت', 'اشتريت', 'استلمت', 'قبضت', 'بعت', 'وصلني', cur, curName(cur)]) {
    note = note.replaceAll(w, ' ');
  }
  note = note.replaceAll(RegExp(r'\s+'), ' ').trim();
  return CashLine(id: newId(), date: DateTime.now().millisecondsSinceEpoch, amount: amount, income: income, cur: cur, cat: cat.isEmpty ? 'أخرى' : cat, note: note);
}

/// The boxes, the first («نقد») always there.
List<CashBox> allBoxes() {
  final l = Ledger.I;
  // the first box's own colour is kept under the mark '_cash'
  final own = l.boxes.where((b) => b.id == '_cash').toList();
  return [CashBox(id: '', name: tr('نقد'), kind: 'cash', color: own.isEmpty ? 0xFFFF6B5E : own.first.color), ...l.boxes.where((b) => b.id != '_cash')];
}
String boxName(String id) => allBoxes().firstWhere((b) => b.id == id, orElse: () => allBoxes().first).name;
IconData boxIcon(String kind) => kind == 'bank' ? CupertinoIcons.building_2_fill : (kind == 'wallet' ? CupertinoIcons.device_phone_portrait : CupertinoIcons.money_dollar);

/// What is in a box now, in each currency: all that came in less all that went out.
Map<String, double> boxBalance(String id) {
  final m = <String, double>{};
  for (final c in Ledger.I.cash.where((c) => c.box == id)) {
    m[c.cur] = (m[c.cur] ?? 0) + (c.income ? c.amount : -c.amount);
  }
  m.removeWhere((_, v) => v.abs() < 0.005);
  return m;
}

/// «الصندوق»: his money in his boxes, what came in and what went out, and where it went.
class CashScreen extends StatefulWidget {
  const CashScreen({super.key});
  @override
  State<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends State<CashScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int _span = 3; // 0: 7 days, 1: 30 days, 2: 90 days, 3: a month
  String? _cur;
  String? _box; // null: all boxes
  final _q = TextEditingController();
  bool _searching = false;
  Ledger get l => Ledger.I;

  @override
  void initState() {
    super.initState();
    kindIconOf = kindIcon;
    kindColorOf = kindColor;
    l.runRepeats();
  }

  Future<void> _tools(BuildContext bc) async {
    final v = await showGlassMenuFrom<String>(bc, [
      MenuItem('budget', tr('الميزانية الشهرية'), Icons.donut_large_rounded),
      MenuItem('repeat', tr('الصرف المتكرر'), Icons.event_repeat_rounded),
      MenuItem('xls', tr('جدول إكسل للصندوق'), Icons.grid_on_rounded),
      MenuItem('boxes', tr('خزنة جديدة'), Icons.account_balance_wallet_rounded),
    ]);
    if (v == null || !mounted) return;
    switch (v) {
      case 'budget':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => BudgetsScreen(kinds: cashKinds(false))));
      case 'repeat':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RepeatsScreen(edit: editRepeat)));
      case 'xls':
        await shareCashCsv(boxName);
      case 'boxes':
        await editBox(context, null);
    }
  }

  static const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

  (int, int) get _range {
    final now = DateTime.now();
    if (_span == 3) return (_month.millisecondsSinceEpoch, DateTime(_month.year, _month.month + 1).millisecondsSinceEpoch);
    final days = [7, 30, 90][_span];
    final end = DateTime(now.year, now.month, now.day + 1);
    return (end.subtract(Duration(days: days)).millisecondsSinceEpoch, end.millisecondsSinceEpoch);
  }

  Future<void> _quick() async {
    final t = await askText(context, tr('اكتب كما تتكلم'), hint: tr('مثل: دفعت 530 دولار إيجار المحل'));
    if (t == null || t.trim().isEmpty || !mounted) return;
    final c = readCash(t);
    if (c == null) {
      toast(context, tr('اكتب المبلغ بالأرقام'), bad: true);
      return;
    }
    c.box = _box ?? '';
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
                Text('$y', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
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
                          child: Text(tr(_months[m - 1]), style: TextStyle(fontWeight: FontWeight.w700, color: later ? mutedOf(bc).withValues(alpha: 0.5) : null)),
                        ),
                      );
                    }),
                ],
              ),
              const SizedBox(height: 10),
              TextButton(onPressed: () => Navigator.pop(bc, DateTime(now.year, now.month)), child: Text(tr('هذا الشهر'), style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
        ),
      ),
    );
    if (v != null && mounted) setState(() => _month = v);
  }

  CashLine _blank(bool income) =>
      CashLine(id: newId(), date: DateTime.now().millisecondsSinceEpoch, amount: 0, income: income, cur: _cur ?? l.defaultCur, cat: income ? cashKinds(true).first : cashKinds(false).first, box: _box ?? '');

  String _dayName(DateTime d) {
    final now = DateTime.now();
    final a = DateTime(d.year, d.month, d.day), b = DateTime(now.year, now.month, now.day);
    final diff = b.difference(a).inDays;
    if (diff == 0) return tr('اليوم');
    if (diff == 1) return tr('أمس');
    return dateText(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: l,
          builder: (context, _) {
            final muted = mutedOf(context);
            final dark = isDark(context);
            final curs = {...l.cash.map((e) => e.cur)}.toList();
            if (_cur == null || !(curs.contains(_cur) || _cur == l.defaultCur)) _cur = curs.contains(l.defaultCur) || curs.isEmpty ? l.defaultCur : curs.first;
            final cur = _cur!;
            final (from, to) = _range;
            bool inBox(CashLine c) => _box == null || c.box == _box;
            final k = normName(westDigits(_q.text.trim()));
            bool hit(CashLine c) =>
                k.isEmpty || normName(c.note).contains(k) || normName(c.who).contains(k) || normName(tr(c.cat)).contains(k) || normName(c.cat).contains(k) || money(c.amount).replaceAll(',', '').contains(k);
            final mine = l.cash.where((c) => c.cur == cur && c.date >= from && c.date < to && inBox(c) && hit(c)).toList()..sort((a, b) => b.date.compareTo(a.date));
            final now0 = DateTime.now();
            final real = mine.where((c) => c.xfer.isEmpty);
            double sum(Iterable<CashLine> x, bool inc) => x.where((c) => c.income == inc).fold(0.0, (s, c) => s + c.amount);
            final inn = sum(real, true), out = sum(real, false);
            // the same length of time just before, to compare the spending
            final len = to - from;
            final prevFrom = _span == 3 ? DateTime(_month.year, _month.month - 1).millisecondsSinceEpoch : from - len;
            final prevOut = l.cash
                .where((c) => c.cur == cur && !c.income && c.xfer.isEmpty && c.date >= prevFrom && c.date < from && inBox(c))
                .fold(0.0, (s, c) => s + c.amount);
            final change = prevOut <= 0 ? null : ((out - prevOut) * 100 / prevOut).round();
            // what was left in each box after each line, worked out over all the lines
            final after = <String, double>{};
            {
              final run = <String, double>{};
              for (final c in (List.of(l.cash)..sort((a, b) => a.date != b.date ? a.date.compareTo(b.date) : a.id.compareTo(b.id)))) {
                final k = '${c.box}|${c.cur}';
                run[k] = (run[k] ?? 0) + (c.income ? c.amount : -c.amount);
                after[c.id] = run[k]!;
              }
            }
            // the budgets of this month, in the default currency
            final mStart = DateTime(now0.year, now0.month).millisecondsSinceEpoch;
            final budgetRows = [
              for (final e in l.budgets.entries)
                (
                  e.key,
                  e.value,
                  l.cash.where((c) => !c.income && c.xfer.isEmpty && c.cat == e.key && c.cur == l.defaultCur && c.date >= mStart).fold(0.0, (s, c) => s + c.amount)
                )
            ]..sort((a, b) => (b.$3 / b.$2).compareTo(a.$3 / a.$2));

            // what all his boxes hold now (or the chosen box)
            final all = <String, double>{};
            for (final c in l.cash.where(inBox)) {
              all[c.cur] = (all[c.cur] ?? 0) + (c.income ? c.amount : -c.amount);
            }
            final held = all[cur] ?? 0;
            final others = all.entries.where((e) => e.key != cur && e.value.abs() > 0.005).toList();

            final kinds = <String, double>{};
            for (final c in real.where((c) => !c.income)) {
              kinds[c.cat] = (kinds[c.cat] ?? 0) + c.amount;
            }
            final kindList = kinds.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
            final shown = kindList.take(6).toList();
            if (kindList.length > 6) shown.add(MapEntry('أخرى', kindList.skip(6).fold(0.0, (s, e) => s + e.value)));

            final whom = <String, double>{};
            for (final c in real.where((c) => !c.income && c.who.isNotEmpty)) {
              whom[c.who] = (whom[c.who] ?? 0) + c.amount;
            }
            final whomList = whom.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

            final now = DateTime.now();
            final dues = l.reminders.where((r) => !r.done && r.date < now.add(const Duration(days: 30)).millisecondsSinceEpoch).toList()
              ..sort((a, b) => a.date.compareTo(b.date));

            final days = <String, List<CashLine>>{};
            for (final c in mine) {
              days.putIfAbsent(_dayName(DateTime.fromMillisecondsSinceEpoch(c.date)), () => []).add(c);
            }

            return ListView(
              padding: EdgeInsets.only(bottom: barRoom(context)),
              children: [
                PageHead(title: tr('الصندوق'), actions: [
                  IconButton(
                      tooltip: tr('بحث'),
                      icon: Icon(_searching ? CupertinoIcons.xmark : CupertinoIcons.search),
                      onPressed: () => setState(() {
                            _searching = !_searching;
                            if (!_searching) _q.clear();
                          })),
                  IconButton(tooltip: tr('اكتب كما تتكلم'), icon: const Icon(Icons.lightbulb_outline_rounded), onPressed: _quick),
                  Builder(builder: (bc) => IconButton(tooltip: tr('المزيد'), icon: const Icon(CupertinoIcons.ellipsis_circle), onPressed: () => _tools(bc))),
                ]),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: _searching
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                          child: SearchPill(controller: _q, hint: tr('ابحث في الوصف أو الشخص أو المبلغ'), onChanged: (_) => setState(() {})),
                        )
                      : const SizedBox(width: double.infinity),
                ),

                // what he holds, and this time's in and out
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2C2C2E), Color(0xFF0A0A0A)]),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.30), blurRadius: 22, offset: const Offset(0, 10))],
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_box == null ? tr('مجموع خزائنك') : boxName(_box!), style: const TextStyle(color: Color(0xFFAEAEB2), fontWeight: FontWeight.w600, fontSize: 13.5)),
                      const SizedBox(height: 4),
                      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(money(held), style: TextStyle(color: held < 0 ? const Color(0xFFFFB4A8) : Colors.white, fontSize: 36, fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Text(curName(cur), style: const TextStyle(color: Color(0xFFE5E5EA), fontWeight: FontWeight.w700)),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        _HeroChip(icon: CupertinoIcons.arrow_up_right, text: '${tr('صرف')} ${money(out)}'),
                        _HeroChip(icon: CupertinoIcons.arrow_down_left, text: '${tr('دخل')} ${money(inn)}'),
                        if (change != null && change != 0)
                          _HeroChip(
                              icon: change > 0 ? CupertinoIcons.arrow_up : CupertinoIcons.arrow_down,
                              text: change > 0 ? tr('صرف أكثر من قبله {0}%', [change]) : tr('صرف أقل من قبله {0}%', [-change])),
                        for (final e in others.take(3))
                          _HeroChip(icon: CupertinoIcons.money_dollar_circle, text: '${money(e.value)} ${curName(e.key)}', onTap: () => setState(() => _cur = e.key)),
                      ]),
                    ]),
                  ),
                ),

                // his boxes, side by side
                SizedBox(
                  height: 128,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
                    children: [
                      for (final b in allBoxes())
                        _BoxCard(
                          box: b,
                          bal: boxBalance(b.id),
                          cur: cur,
                          on: _box == b.id,
                          onTap: () => setState(() => _box = _box == b.id ? null : b.id),
                          onLong: () => editBox(context, b),
                        ),
                      _NewBox(onTap: () => editBox(context, null)),
                    ],
                  ),
                ),

                // the five doings
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                    _Do(icon: CupertinoIcons.arrow_up_right, label: tr('صرف'), color: const Color(0xFFFF3B30), onTap: () => editCash(context, _blank(false), isNew: true)),
                    _Do(icon: CupertinoIcons.arrow_down_left, label: tr('دخل'), color: const Color(0xFF34C759), onTap: () => editCash(context, _blank(true), isNew: true)),
                    _Do(icon: CupertinoIcons.arrow_right_arrow_left, label: tr('تحويل'), color: const Color(0xFF007AFF), onTap: () => moveBetween(context, cur)),
                    _Do(icon: CupertinoIcons.person_2_fill, label: tr('دين'), color: const Color(0xFFFF9500), onTap: () => openQuick(context)),
                    _Do(icon: CupertinoIcons.person_3_fill, label: tr('حسبة'), color: const Color(0xFFAF52DE), onTap: () => splitBill(context, cur)),
                  ]),
                ),

                // which time, which currency
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: LensTabs(
                    items: [tr('7 أيام'), tr('30 يوم'), tr('90 يوم'), _span == 3 ? (_month.year == DateTime.now().year ? tr(_months[_month.month - 1]) : '${tr(_months[_month.month - 1])} ${_month.year}') : tr('الشهر')],
                    selected: _span,
                    onChanged: (i) {
                      if (i == 3 && _span == 3) _pickMonth();
                      setState(() => _span = i);
                    },
                  ),
                ),
                if (curs.length > 1) Pills<String>(scroll: true, values: curs, selected: cur, label: curName, onChanged: (c) => setState(() => _cur = c)),

                // where it went
                if (shown.isNotEmpty)
                  GroupCard(title: tr('على ماذا صرفت'), children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                      child: Row(children: [
                        TweenAnimationBuilder<double>(
                          key: ValueKey('$from$cur$_box'),
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 900),
                          curve: Curves.easeOutCubic,
                          builder: (_, g, __) => SizedBox(
                            width: 132,
                            height: 132,
                            child: CustomPaint(
                              painter: DonutPainter([for (final e in shown) e.value], [for (final e in shown) kindColor(e.key)], grow: g, width: 22),
                              child: Center(
                                child: Column(mainAxisSize: MainAxisSize.min, children: [
                                  FittedBox(child: Text(money(out), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
                                  Text(curName(cur), style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                                ]),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(children: [
                            for (final e in shown)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(children: [
                                  Container(width: 10, height: 10, decoration: BoxDecoration(color: kindColor(e.key), borderRadius: BorderRadius.circular(3))),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(tr(e.key), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                    Text(money(e.value), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                    Text('${out <= 0 ? 0 : (e.value * 100 / out).round()}%', style: TextStyle(color: muted, fontSize: 10.5, fontWeight: FontWeight.w600)),
                                  ]),
                                ]),
                              ),
                          ]),
                        ),
                      ]),
                    ),
                  ]),

                // to whom most of it went
                if (whomList.isNotEmpty)
                  GroupCard(title: tr('لمن دفعت أكثر'), children: [
                    _rows([
                    for (final e in whomList.take(5))
                      GroupTile(
                        icon: Icons.storefront_rounded,
                        title: e.key,
                        subtitle: tr('{0} مرة', [real.where((c) => !c.income && c.who == e.key).length]),
                        trailing: Text(money(e.value), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                    ]),
                  ]),

                // this month's budgets
                if (budgetRows.isNotEmpty)
                  GroupCard(
                    title: tr('الميزانية الشهرية'),
                    action: GestureDetector(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BudgetsScreen(kinds: cashKinds(false)))),
                      child: Text(tr('تعديل'), style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w600)),
                    ),
                    children: [
                      for (final b in budgetRows)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          child: Row(children: [
                            IconSquare(kindIcon(b.$1), size: 32, color: kindColor(b.$1)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Expanded(child: Text(tr(b.$1), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
                                  Text('${money(b.$3)} / ${money(b.$2)}',
                                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: b.$3 > b.$2 ? const Color(0xFFFF3B30) : mutedOf(context))),
                                ]),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(5),
                                  child: LinearProgressIndicator(
                                    value: (b.$3 / b.$2).clamp(0.0, 1.0),
                                    minHeight: 7,
                                    backgroundColor: kindColor(b.$1).withValues(alpha: 0.14),
                                    color: b.$3 > b.$2 ? const Color(0xFFFF3B30) : (b.$3 > b.$2 * 0.8 ? const Color(0xFFFF9500) : kindColor(b.$1)),
                                  ),
                                ),
                              ]),
                            ),
                          ]),
                        ),
                    ],
                  ),

                // what is due soon, nearest first
                if (dues.isNotEmpty)
                  GroupCard(title: tr('المستحقات القادمة'), children: [
                    _rows([
                    for (final r in dues.take(5))
                      Builder(builder: (_) {
                        final a = l.account(r.acc);
                        final d = DateTime.fromMillisecondsSinceEpoch(r.date);
                        final late = d.isBefore(DateTime(now.year, now.month, now.day));
                        return GroupTile(
                          icon: late ? CupertinoIcons.exclamationmark_circle_fill : CupertinoIcons.calendar,
                          color: late ? kRed : null,
                          title: a?.name ?? '',
                          subtitle: [if (r.note.isNotEmpty) r.note, late ? tr('متأخر') : _dayName(d)].join(' · '),
                          trailing: r.amount == null
                              ? null
                              : Text('${money(r.amount!)} ${curName(r.cur ?? l.defaultCur)}',
                                  style: TextStyle(color: r.payDir == -1 ? kGreen : kRed, fontWeight: FontWeight.w700, fontSize: 13.5)),
                          onTap: a == null ? null : () => openStatement(context, a),
                        );
                      }),
                    ]),
                  ]),

                // the lines, day by day
                if (mine.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(34),
                    child: Text(k.isNotEmpty ? tr('لا شيء بهذا البحث') : tr('لا شيء هنا بعد.\nسجّل دخلك ومصروفك من الأزرار، وهي منفصلة عن حسابات الناس.'),
                        textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.8, fontSize: 14.5)),
                  )
                else
                  for (final d in days.entries)
                    GroupCard(title: d.key, children: [
                      _rows([
                        for (final c in d.value) _LineRow(c: c, dark: dark, left: after[c.id], onTap: () => c.xfer.isEmpty ? editCash(context, c) : _dropMove(c)),
                      ]),
                    ]),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _dropMove(CashLine c) async {
    final ok = await confirm(context, tr('تحويل بين خزائنك'), tr('{0} من {1}', [money(c.amount), boxName(c.box)]), yes: tr('حذف التحويل'), danger: true);
    if (!ok) return;
    l.cash.removeWhere((x) => x.xfer == c.xfer);
    l.touch();
  }
}

class _HeroChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  const _HeroChip({required this.icon, required this.text, this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withValues(alpha: 0.14))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: const Color(0xFFE5E5EA)),
            const SizedBox(width: 5),
            Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
          ]),
        ),
      );
}

class _BoxCard extends StatelessWidget {
  final CashBox box;
  final Map<String, double> bal;
  final String cur;
  final bool on;
  final VoidCallback onTap, onLong;
  const _BoxCard({required this.box, required this.bal, required this.cur, required this.on, required this.onTap, required this.onLong});
  @override
  Widget build(BuildContext context) {
    final c = Color(box.color);
    final main = bal[cur] ?? 0;
    final more = bal.entries.where((e) => e.key != cur).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLong,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 172,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color.lerp(c, Colors.white, 0.08)!, Color.lerp(c, Colors.black, 0.14)!]),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: on ? const Color(0xFFE5E5EA) : Colors.transparent, width: 2.2),
            boxShadow: [BoxShadow(color: c.withValues(alpha: 0.22), blurRadius: 12, offset: const Offset(0, 6))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(box.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15))),
              Icon(boxIcon(box.kind), color: Colors.white70, size: 18),
            ]),
            if (box.id.isNotEmpty)
              Text(box.kind == 'bank' ? tr('بنك') : (box.kind == 'wallet' ? tr('محفظة') : tr('نقد')),
                  style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w600, fontSize: 11)),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text('${money(main)} ${curName(cur)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18)),
            ),
            if (more.isNotEmpty)
              Text('${money(more.first.value)} ${curName(more.first.key)}${more.length > 1 ? ' +${more.length - 1}' : ''}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 11.5)),
          ]),
        ),
      ),
    );
  }
}

class _NewBox extends StatelessWidget {
  final VoidCallback onTap;
  const _NewBox({required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Container(
            width: 96,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: kGold.withValues(alpha: 0.5), width: 1.4)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(CupertinoIcons.plus_circle_fill, color: kGoldDeep, size: 28),
              const SizedBox(height: 6),
              Text(tr('خزنة'), style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

class _Do extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Do({required this.icon, required this.label, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: aboutOf(label) == null ? null : () => explain(context, aboutOf(label)),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: isDark(context) ? Colors.white.withValues(alpha: 0.12) : Colors.white, shape: BoxShape.circle),
              child: Icon(icon, color: (color == kGreen || color == kRed) ? color : inkOf(context), size: 24),
            ),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: inkOf(context))),
          ]),
        ),
      );
}

class _LineRow extends StatelessWidget {
  final CashLine c;
  final bool dark;
  final VoidCallback onTap;
  final double? left;
  const _LineRow({required this.c, required this.dark, required this.onTap, this.left});
  @override
  Widget build(BuildContext context) {
    final move = c.xfer.isNotEmpty;
    final col = move ? const Color(0xFF007AFF) : (c.income ? kGreen : kindColor(c.cat));
    final d = DateTime.fromMillisecondsSinceEpoch(c.date);
    final title = move ? (c.income ? tr('تحويل إلى {0}', [boxName(c.box)]) : tr('تحويل من {0}', [boxName(c.box)])) : (c.note.isNotEmpty ? c.note : (c.who.isNotEmpty ? c.who : tr(c.cat)));
    final sub = [
      if (!move) tr(c.cat),
      if (!move && c.who.isNotEmpty && c.note.isNotEmpty) c.who,
      boxName(c.box),
      '${two(d.hour)}:${two(d.minute)}',
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(children: [
          IconSquare(move ? CupertinoIcons.arrow_right_arrow_left : (c.rec.isNotEmpty ? CupertinoIcons.repeat : kindIcon(c.cat)), size: 36, color: col),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w500, fontSize: 12)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${c.income ? '+' : '−'}${money(c.amount)}',
                style: TextStyle(color: move ? mutedOf(context) : (c.income ? kGreen : kRed), fontWeight: FontWeight.w700, fontSize: 15.5)),
            if (left != null)
              Text(tr('الباقي {0}', [money(left!)]), style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w500, fontSize: 11.5)),
          ]),
        ]),
      ),
    );
  }
}

/// A row of choices that wraps, the chosen one filled with the app's colour.
class _Choices extends StatelessWidget {
  final List<String> values;
  final String selected;
  final String Function(String) label;
  final ValueChanged<String> onPick;
  final IconData Function(String)? icon;
  final Color Function(String)? color;
  final Widget? tail;
  const _Choices({required this.values, required this.selected, required this.label, required this.onPick, this.icon, this.color, this.tail});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final v in values)
        Builder(builder: (_) {
          final on = v == selected;
          final c = color?.call(v) ?? kGreen;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onPick(v);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: on ? c : (dark ? Colors.white.withValues(alpha: 0.06) : Colors.white),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: on ? c : (dark ? Colors.white24 : Colors.black12)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon!(v), size: 15, color: on ? Colors.white : c), const SizedBox(width: 6)],
                Text(label(v), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: on ? Colors.white : inkOf(context))),
              ]),
            ),
          );
        }),
      if (tail != null) tail!,
    ]);
  }
}

/// Rows that share one card, a thin line between each two.
Widget _rows(List<Widget> rows) => Builder(
      builder: (c) => Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Padding(padding: const EdgeInsetsDirectional.only(start: 68, end: 16), child: Container(height: 0.6, color: isDark(c) ? Colors.white12 : const Color(0x1F3C3C43))),
          rows[i],
        ],
      ]),
    );

Widget _label(BuildContext c, String s) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Text(s, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: inkOf(c))),
    );

/// Writes or changes one line of the box.
Future<void> editCash(BuildContext context, CashLine c, {bool isNew = false}) async {
  final l = Ledger.I;
  final amount = TextEditingController(text: c.amount > 0 ? money(c.amount).replaceAll(',', '') : '');
  final note = TextEditingController(text: c.note);
  final who = TextEditingController(text: c.who);
  var income = c.income, cur = c.cur, cat = c.cat, box = c.box, date = DateTime.fromMillisecondsSinceEpoch(c.date);
  // the ones he paid most, to pick again with a touch
  final past = <String, int>{};
  for (final x in l.cash.where((x) => x.who.isNotEmpty)) {
    past[x.who] = (past[x.who] ?? 0) + 1;
  }
  final pastWho = (past.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).map((e) => e.key).take(8).toList();
  final v = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => StatefulBuilder(builder: (bc, set) {
      final base = cashKinds(income);
      final cats = [...base, ...l.cashCats.where((x) => !base.contains(x))];
      if (!cats.contains(cat)) cats.insert(0, cat);
      final col = income ? kGreen : kRed;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(bc).size.height * 0.88),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                LensTabs(items: [tr('صرف'), tr('دخل')], selected: income ? 1 : 0, onChanged: (i) => set(() {
                      income = i == 1;
                      cat = cashKinds(income).first;
                    })),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(color: col.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(22), border: Border.all(color: col.withValues(alpha: 0.25))),
                  child: TextField(
                    controller: amount,
                    autofocus: isNew && c.amount <= 0,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 38, fontWeight: FontWeight.w700, color: col),
                    decoration: InputDecoration(
                        hintText: '0',
                        suffixText: curName(cur),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14)),
                  ),
                ),
                if (l.currencies.length > 1) ...[
                  _label(bc, tr('العملة')),
                  _Choices(values: l.currencies, selected: cur, label: curName, onPick: (x) => set(() => cur = x)),
                ],
                _label(bc, tr('التصنيف')),
                _Choices(
                  values: cats,
                  selected: cat,
                  label: tr,
                  icon: kindIcon,
                  color: (k) => income ? kGreen : kindColor(k),
                  onPick: (x) => set(() => cat = x),
                  tail: ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 18),
                    label: Text(tr('نوع جديد')),
                    onPressed: () async {
                      final n = await askText(bc, tr('نوع جديد'), hint: tr('مثل: صيانة'));
                      if (n == null || n.trim().isEmpty) return;
                      if (!l.cashCats.contains(n.trim())) l.cashCats.add(n.trim());
                      set(() => cat = n.trim());
                    },
                  ),
                ),
                _label(bc, income ? tr('إلى أي خزنة') : tr('من أي خزنة')),
                _Choices(
                  values: [for (final b in allBoxes()) b.id],
                  selected: box,
                  label: boxName,
                  icon: (id) => boxIcon(allBoxes().firstWhere((b) => b.id == id).kind),
                  color: (id) => Color(allBoxes().firstWhere((b) => b.id == id).color),
                  onPick: (x) => set(() => box = x),
                ),
                _label(bc, income ? tr('ممن؟') : tr('لمن دفعت؟')),
                TextField(
                  controller: who,
                  decoration: InputDecoration(hintText: income ? tr('مثل: اسم الشركة أو الشخص') : tr('مثل: اسم المحل أو الشركة أو الشخص'), prefixIcon: const Icon(Icons.storefront_rounded)),
                ),
                if (pastWho.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final p in pastWho)
                      ActionChip(visualDensity: VisualDensity.compact, label: Text(p), onPressed: () => set(() => who.text = p)),
                  ]),
                ],
                _label(bc, tr('وصف')),
                TextField(controller: note, decoration: InputDecoration(hintText: tr('اختياري'))),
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
                  Expanded(flex: 2, child: SoftButton(label: tr('سجّل'), color: col, height: 54, onTap: () => Navigator.pop(bc, 'save'))),
                ]),
              ]),
            ),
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
    ..box = box
    ..who = who.text.trim()
    ..note = note.text.trim()
    ..date = date.millisecondsSinceEpoch;
  if (!l.cash.any((x) => x.id == c.id)) l.cash.add(c);
  l.touch();
  final warn = income ? null : budgetWord(cat);
  if (warn != null) {
    toast(context, warn, bad: true);
  } else if (isNew) {
    toast(context, income ? tr('سُجّل الدخل') : tr('سُجّل المصروف'));
  }
}

const _kBoxColors = [0xFFFF6B5E, 0xFF30B0C7, 0xFF007AFF, 0xFF34C759, 0xFFAF52DE, 0xFFFF9500, 0xFF5856D6, 0xFF8E8E93];

/// Adds a box, or changes one (the first, «نقد», keeps its place and can't be deleted).
Future<void> editBox(BuildContext context, CashBox? b) async {
  final l = Ledger.I;
  final isNew = b == null;
  final first = b != null && b.id.isEmpty;
  final name = TextEditingController(text: b?.name ?? '');
  var kind = b?.kind ?? 'bank';
  var color = b?.color ?? _kBoxColors[(allBoxes().length) % _kBoxColors.length];
  final v = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => StatefulBuilder(
      builder: (bc, set) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(isNew ? tr('خزنة جديدة') : tr('تعديل الخزنة'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(tr('مكان تحفظ فيه مالك: نقد، أو بنك، أو محفظة.'), textAlign: TextAlign.center, style: TextStyle(color: mutedOf(bc), fontWeight: FontWeight.w500)),
              const SizedBox(height: 12),
              if (!first) ...[
                TextField(controller: name, autofocus: isNew, decoration: InputDecoration(hintText: tr('مثل: بنك الكريمي، أو محفظة جيب'))),
                _label(bc, tr('النوع')),
                _Choices(
                  values: const ['bank', 'wallet', 'cash'],
                  selected: kind,
                  label: (k) => k == 'bank' ? tr('بنك') : (k == 'wallet' ? tr('محفظة') : tr('نقد')),
                  icon: boxIcon,
                  onPick: (k) => set(() => kind = k),
                ),
              ],
              _label(bc, tr('اللون')),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final c in _kBoxColors)
                  GestureDetector(
                    onTap: () => set(() => color = c),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: color == c ? inkOf(bc) : Colors.transparent, width: 3)),
                    ),
                  ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                if (!isNew && !first) ...[
                  Expanded(child: SoftButton(label: tr('حذف'), color: kRed, onTap: () => Navigator.pop(bc, 'del'))),
                  const SizedBox(width: 10),
                ],
                Expanded(flex: 2, child: SoftButton(label: tr('حفظ'), onTap: () => Navigator.pop(bc, 'save'))),
              ]),
            ]),
          ),
        ),
      ),
    ),
  );
  if (v == null || !context.mounted) return;
  if (v == 'del') {
    final ok = await confirm(context, tr('حذف الخزنة'), tr('ما سُجّل فيها ينتقل إلى «نقد»، ولا يُحذف شيء منه.'), yes: tr('حذف'), danger: true);
    if (!ok) return;
    for (final c in l.cash.where((c) => c.box == b!.id)) {
      c.box = '';
    }
    l.boxes.removeWhere((x) => x.id == b!.id);
    l.touch();
    return;
  }
  if (first) {
    // the first box's colour is kept with the others, under its own mark
    final i = l.boxes.indexWhere((x) => x.id == '_cash');
    if (i < 0) {
      l.boxes.insert(0, CashBox(id: '_cash', name: '', color: color));
    } else {
      l.boxes[i].color = color;
    }
    l.touch();
    return;
  }
  final n = name.text.trim();
  if (n.isEmpty) {
    toast(context, tr('اكتب اسم الخزنة'), bad: true);
    return;
  }
  if (isNew) {
    l.boxes.add(CashBox(id: newId(), name: n, kind: kind, color: color));
  } else {
    b
      ..name = n
      ..kind = kind
      ..color = color;
  }
  l.touch();
}

/// Money moved from one of his boxes to another: out of the one and into the other, kept out of
/// what came in and what went out.
Future<void> moveBetween(BuildContext context, String cur0) async {
  final l = Ledger.I;
  final boxes = allBoxes();
  if (boxes.length < 2) {
    toast(context, tr('أضف خزنة ثانية أولًا، مثل بنك أو محفظة'));
    await editBox(context, null);
    return;
  }
  final amount = TextEditingController();
  var cur = cur0, from = boxes[0].id, to = boxes[1].id;
  final v = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => StatefulBuilder(
      builder: (bc, set) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('تحويل بين خزائنك'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              TextField(
                controller: amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700),
                decoration: InputDecoration(hintText: '0', suffixText: curName(cur)),
              ),
              if (l.currencies.length > 1) ...[
                _label(bc, tr('العملة')),
                _Choices(values: l.currencies, selected: cur, label: curName, onPick: (x) => set(() => cur = x)),
              ],
              _label(bc, tr('من')),
              _Choices(values: [for (final b in boxes) b.id], selected: from, label: boxName, color: (id) => Color(boxes.firstWhere((b) => b.id == id).color), onPick: (x) => set(() {
                    from = x;
                    if (to == x) to = boxes.firstWhere((b) => b.id != x).id;
                  })),
              _label(bc, tr('إلى')),
              _Choices(
                  values: [for (final b in boxes.where((b) => b.id != from)) b.id],
                  selected: to,
                  label: boxName,
                  color: (id) => Color(boxes.firstWhere((b) => b.id == id).color),
                  onPick: (x) => set(() => to = x)),
              const SizedBox(height: 16),
              SoftButton(label: tr('حوّل'), icon: CupertinoIcons.arrow_right_arrow_left, height: 54, onTap: () => Navigator.pop(bc, true)),
            ]),
          ),
        ),
      ),
    ),
  );
  if (v != true || !context.mounted) return;
  final a = double.tryParse(westDigits(amount.text.trim()).replaceAll(',', ''));
  if (a == null || a <= 0) {
    toast(context, tr('اكتب المبلغ بالأرقام'), bad: true);
    return;
  }
  final x = newId(), now = DateTime.now().millisecondsSinceEpoch;
  l.cash.add(CashLine(id: newId(), date: now, amount: a, income: false, cur: cur, cat: 'تحويل', box: from, xfer: x));
  l.cash.add(CashLine(id: newId(), date: now, amount: a, income: true, cur: cur, cat: 'تحويل', box: to, xfer: x));
  l.touch();
  toast(context, tr('حُوّل {0} من {1} إلى {2}', [money(a), boxName(from), boxName(to)]));
}

/// «حسبة»: a bill shared with friends. His share goes in the box as spent, and what each friend owes
/// him goes into that friend's account in the book.
Future<void> splitBill(BuildContext context, String cur0) async {
  final l = Ledger.I;
  if (!await mayWrite(context) || !context.mounted) return;
  final total = TextEditingController(), extra = TextEditingController(), what = TextEditingController();
  final people = <Account>[];
  final own = <String, TextEditingController>{};
  var equal = true, cur = cur0, box = '';
  double parse(TextEditingController c) => double.tryParse(westDigits(c.text.trim()).replaceAll(',', '')) ?? 0;
  final v = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => StatefulBuilder(builder: (bc, set) {
      final n = people.length + 1;
      final all = parse(total) + parse(extra);
      final share = n == 0 ? 0.0 : all / n;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(bc).size.height * 0.9),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('حسبة'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                Text(tr('دفعتَ عن أصحابك؟ نصيبك يُسجّل مصروفًا، ونصيب كل واحد دَينًا لك عنده.'),
                    textAlign: TextAlign.center, style: TextStyle(color: mutedOf(bc), fontWeight: FontWeight.w500, height: 1.6)),
                const SizedBox(height: 10),
                LensTabs(items: [tr('بالتساوي'), tr('كل واحد بحصته')], selected: equal ? 0 : 1, onChanged: (i) => set(() => equal = i == 0)),
                if (equal) ...[
                  _label(bc, tr('مبلغ الحسبة')),
                  TextField(controller: total, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => set(() {}), decoration: InputDecoration(hintText: '0', suffixText: curName(cur))),
                  _label(bc, tr('سعر التوصيل (اختياري)')),
                  TextField(controller: extra, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => set(() {}), decoration: const InputDecoration(hintText: '0')),
                ],
                if (l.currencies.length > 1) ...[
                  _label(bc, tr('العملة')),
                  _Choices(values: l.currencies, selected: cur, label: curName, onPick: (x) => set(() => cur = x)),
                ],
                _label(bc, tr('كم على كل واحد')),
                GroupCard(padding: EdgeInsets.zero, children: [
                  _rows([
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: kGreen, child: Icon(CupertinoIcons.person_fill, color: Colors.white, size: 18)),
                    title: Text(tr('أنت'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(tr('دفعتَ')),
                    trailing: equal
                        ? Text(money(share), style: const TextStyle(fontWeight: FontWeight.w700))
                        : SizedBox(
                            width: 90,
                            child: TextField(
                                controller: own.putIfAbsent('', () => TextEditingController()),
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textAlign: TextAlign.center,
                                onChanged: (_) => set(() {}),
                                decoration: const InputDecoration(hintText: '0', isDense: true))),
                  ),
                  for (final p in people)
                    ListTile(
                      leading: CircleAvatar(child: Text(p.name.characters.first)),
                      title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (equal)
                          Text(money(share), style: const TextStyle(fontWeight: FontWeight.w700))
                        else
                          SizedBox(
                              width: 90,
                              child: TextField(
                                  controller: own.putIfAbsent(p.id, () => TextEditingController()),
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.center,
                                  onChanged: (_) => set(() {}),
                                  decoration: const InputDecoration(hintText: '0', isDense: true))),
                        IconButton(icon: const Icon(CupertinoIcons.xmark_circle_fill, size: 20), onPressed: () => set(() => people.remove(p))),
                      ]),
                    ),
                  ListTile(
                    leading: const Icon(CupertinoIcons.person_add_solid, color: kGoldDeep),
                    title: Text(tr('أضف صاحبًا من حساباتك'), style: TextStyle(fontWeight: FontWeight.w700, color: toneOf(bc))),
                    onTap: () async {
                      final a = await pickAccount(bc, title: tr('مع من الحسبة؟'));
                      if (a != null && !people.any((x) => x.id == a.id)) set(() => people.add(a));
                    },
                  ),
                  ]),
                ]),
                if (people.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                    child: Text(
                      tr('يُسجّل نصيبك {0} مصروفًا، وديونٌ لك عند {1} من أصحابك.', [
                        money(equal ? share : parse(own[''] ?? TextEditingController())),
                        people.length,
                      ]),
                      style: TextStyle(color: mutedOf(bc), fontWeight: FontWeight.w500, fontSize: 12.5),
                    ),
                  ),
                _label(bc, tr('على ماذا؟')),
                TextField(controller: what, decoration: InputDecoration(hintText: tr('مثل: عشاء مع الشباب'))),
                _label(bc, tr('من أي خزنة')),
                _Choices(values: [for (final b in allBoxes()) b.id], selected: box, label: boxName, onPick: (x) => set(() => box = x)),
                const SizedBox(height: 16),
                SoftButton(label: tr('سجّل الحسبة'), height: 54, onTap: () => Navigator.pop(bc, true)),
              ]),
            ),
          ),
        ),
      );
    }),
  );
  if (v != true || !context.mounted) return;
  if (people.isEmpty) {
    toast(context, tr('أضف صاحبًا واحدًا على الأقل'), bad: true);
    return;
  }
  final all = parse(total) + parse(extra);
  final share = all / (people.length + 1);
  final mine = equal ? share : parse(own[''] ?? TextEditingController());
  final label = what.text.trim().isEmpty ? tr('حسبة') : what.text.trim();
  var count = 0;
  for (final p in people) {
    final a = equal ? share : parse(own[p.id] ?? TextEditingController());
    if (a <= 0) continue;
    l.addEntry(acc: p.id, amount: double.parse(a.toStringAsFixed(2)), dir: kOwedToMe, cur: cur, note: tr('نصيبه من {0}', [label]));
    count++;
  }
  if (mine > 0) {
    l.cash.add(CashLine(id: newId(), date: DateTime.now().millisecondsSinceEpoch, amount: double.parse(mine.toStringAsFixed(2)), income: false, cur: cur, cat: 'طعام وشراب', box: box, note: label));
  }
  l.touch();
  toast(context, tr('سُجّلت الحسبة: نصيبك {0}، و{1} ديون لك', [money(mine), count]));
}


/// Adds or changes a line that comes back every month.
Future<void> editRepeat(BuildContext context, Repeat? r) async {
  final l = Ledger.I;
  final isNew = r == null;
  final amount = TextEditingController(text: r == null ? '' : money(r.amount).replaceAll(',', ''));
  final note = TextEditingController(text: r?.note ?? '');
  final who = TextEditingController(text: r?.who ?? '');
  var income = r?.income ?? false, cur = r?.cur ?? l.defaultCur, cat = r?.cat ?? (Ledger.I.shop ? 'إيجار' : 'فواتير'), box = r?.box ?? '', day = r?.day ?? DateTime.now().day.clamp(1, 28);
  final v = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => StatefulBuilder(builder: (bc, set) {
      final kinds = cashKinds(income);
      if (!kinds.contains(cat)) cat = kinds.first;
      final col = income ? kGreen : kRed;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(bc).size.height * 0.88),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(isNew ? tr('صرف متكرر جديد') : tr('تعديل الصرف المتكرر'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                LensTabs(items: [tr('صرف'), tr('دخل')], selected: income ? 1 : 0, onChanged: (i) => set(() => income = i == 1)),
                const SizedBox(height: 12),
                TextField(
                  controller: amount,
                  autofocus: isNew,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: col),
                  decoration: InputDecoration(hintText: '0', suffixText: curName(cur)),
                ),
                if (l.currencies.length > 1) ...[
                  _label(bc, tr('العملة')),
                  _Choices(values: l.currencies, selected: cur, label: curName, onPick: (x) => set(() => cur = x)),
                ],
                _label(bc, tr('التصنيف')),
                _Choices(values: kinds, selected: cat, label: tr, icon: kindIcon, color: (k) => income ? kGreen : kindColor(k), onPick: (x) => set(() => cat = x)),
                _label(bc, tr('في أي يوم من الشهر')),
                SizedBox(
                  height: 44,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (var dd = 1; dd <= 28; dd++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: ChoiceChip(label: Text('$dd'), selected: day == dd, onSelected: (_) => set(() => day = dd)),
                      ),
                  ]),
                ),
                _label(bc, income ? tr('إلى أي خزنة') : tr('من أي خزنة')),
                _Choices(values: [for (final b in allBoxes()) b.id], selected: box, label: boxName, onPick: (x) => set(() => box = x)),
                _label(bc, income ? tr('ممن؟') : tr('لمن دفعت؟')),
                TextField(controller: who, decoration: InputDecoration(hintText: tr('مثل: اسم الشركة أو الشخص'))),
                _label(bc, tr('وصف')),
                TextField(controller: note, decoration: InputDecoration(hintText: tr('مثل: إيجار المحل'))),
                const SizedBox(height: 16),
                Row(children: [
                  if (!isNew) ...[
                    Expanded(child: SoftButton(label: tr('حذف'), color: kRed, onTap: () => Navigator.pop(bc, 'del'))),
                    const SizedBox(width: 10),
                  ],
                  Expanded(flex: 2, child: SoftButton(label: tr('حفظ'), height: 54, onTap: () => Navigator.pop(bc, 'save'))),
                ]),
              ]),
            ),
          ),
        ),
      );
    }),
  );
  if (v == null || !context.mounted) return;
  if (v == 'del') {
    l.repeats.removeWhere((x) => x.id == r!.id);
    l.touch();
    return;
  }
  final a = double.tryParse(westDigits(amount.text.trim()).replaceAll(',', ''));
  if (a == null || a <= 0) {
    toast(context, tr('اكتب المبلغ بالأرقام'), bad: true);
    return;
  }
  if (isNew) {
    l.repeats.add(Repeat(id: newId(), amount: a, income: income, cur: cur, cat: cat, note: note.text.trim(), box: box, who: who.text.trim(), day: day));
  } else {
    r
      ..amount = a
      ..income = income
      ..cur = cur
      ..cat = cat
      ..note = note.text.trim()
      ..box = box
      ..who = who.text.trim()
      ..day = day;
  }
  l.runRepeats();
  l.touch();
  toast(context, tr('يُكتب وحده كل شهر يوم {0}', [day]));
}
