import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/ledger.dart';
import '../services/export.dart';
import 'entry.dart';
import '../l10n/tr.dart';
import 'kit.dart';
import 'statement.dart';
import 'extras.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

/// «التقارير»: the totals, month by month, by group, and every movement of the book.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _tab = 0;
  String? _cur;
  final _q = TextEditingController();

  Ledger get l => Ledger.I;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _pdf(Future<dynamic> Function() make, String name) async {
    await makeAndSharePdf(context, make, name);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: l,
          builder: (context, _) {
            final curs = l.entries.map((e) => e.cur).toSet().toList()..sort((a, b) => a == l.defaultCur ? -1 : (b == l.defaultCur ? 1 : a.compareTo(b)));
            if (_cur == null || !curs.contains(_cur)) _cur = curs.isEmpty ? l.defaultCur : curs.first;
            return ListView(
              padding: EdgeInsets.only(bottom: barRoom(context)),
              children: [
                PageHead(title: tr('التقارير'), actions: [
                  Builder(
                    builder: (bc) => IconButton(
                      tooltip: tr('تصدير'),
                      icon: const Icon(Icons.ios_share_rounded),
                      onPressed: () async {
                        final v = await showGlassMenuFrom<String>(bc, [
                          MenuItem('sum', tr('تقرير إجمالي المبالغ (PDF)'), Icons.summarize_rounded),
                          MenuItem('all', tr('تقرير تفاصيل كل المبالغ (PDF)'), Icons.receipt_long_rounded),
                        ]);
                        if (v == 'sum') _pdf(() => summaryPdf(), tr('تقرير إجمالي المبالغ'));
                        if (v == 'all') _pdf(() => allLinesPdf(), tr('تقرير تفاصيل كل المبالغ'));
                      },
                    ),
                  ),
                ]),
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: LensTabs(items: [tr('الإجمالي'), tr('شهريًا'), tr('المجموعات'), tr('الحركة')], selected: _tab, onChanged: (i) => setState(() => _tab = i)),
                ),
                if (l.entries.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(40),
                    child: Text(tr('لا قيود بعد، وستظهر التقارير هنا حين تبدأ.'), textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.7)),
                  )
                else ...[
                  if ((_tab == 1) && curs.length > 1)
                    Pills<String>(scroll: true, values: curs, selected: _cur!, label: curName, onChanged: (c) => setState(() => _cur = c)),
                  if (_tab == 0) ..._totals(),
                  if (_tab == 1) ..._compare(_cur!),
                  if (_tab == 1) ..._monthly(_cur!),
                  if (_tab == 2) ..._groups(),
                  if (_tab == 3) ..._moves(),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  /// This month against the last, and this year against the last: what was given and what was taken.
  List<Widget> _compare(String cur) {
    final now = DateTime.now();
    (double, double) sums(DateTime a, DateTime b) {
      double out = 0, inn = 0;
      final x = a.millisecondsSinceEpoch, y = b.millisecondsSinceEpoch;
      for (final e in l.entries) {
        if (e.cur != cur || e.date < x || e.date >= y) continue;
        if (e.dir > 0) {
          out += e.amount;
        } else {
          inn += e.amount;
        }
      }
      return (out, inn);
    }

    Widget pair(String title, String a, String b, (double, double) now0, (double, double) before) {
      Widget col(String label, double v, double was, Color c) {
        final ch = was == 0 ? null : (v - was) / was * 100;
        return Expanded(
          child: Column(children: [
            Text(label, style: TextStyle(color: mutedOf(context), fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, child: Text(money(v), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: c))),
            Text(tr('{0}: {1}', [b, money(was)]), style: TextStyle(color: mutedOf(context), fontSize: 11.5)),
            if (ch != null)
              Text('${ch >= 0 ? '▲' : '▼'} ${ch.abs().toStringAsFixed(0)}%',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: ch >= 0 ? kGreen : kRed)),
          ]),
        );
      }

      return GroupCard(title: title, children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            col(tr('عنده لي'), now0.$1, before.$1, kGreen),
            col(tr('عندي له'), now0.$2, before.$2, kRed),
          ]),
        ),
      ]);
    }

    final m0 = DateTime(now.year, now.month), m1 = DateTime(now.year, now.month - 1), m2 = DateTime(now.year, now.month + 1);
    final y0 = DateTime(now.year), y1 = DateTime(now.year - 1), y2 = DateTime(now.year + 1);
    return [
      pair(tr('هذا الشهر مقابل الماضي ({0})', [curName(cur)]), tr('هذا الشهر'), tr('الماضي'), sums(m0, m2), sums(m1, m0)),
      pair(tr('هذه السنة مقابل الماضية ({0})', [curName(cur)]), tr('هذه السنة'), tr('الماضية'), sums(y0, y2), sums(y1, y0)),
    ];
  }

  Widget _stat(String label, String value, Color c, IconData icon) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconSquare(icon, color: c, size: 32),
            const SizedBox(height: 10),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: c))),
            Text(label, style: TextStyle(fontSize: 12.5, color: mutedOf(context), fontWeight: FontWeight.w500)),
          ]),
        ),
      );

  List<Widget> _totals() {
    final t = l.totals();
    final open = l.accounts.where((a) => !a.archived).toList();
    final owing = open.where((a) => l.mainBalance(a).$2 > 0).length;
    final owed = open.where((a) => l.mainBalance(a).$2 < 0).length;
    final settled = open.where((a) => l.isSettled(a.id)).length;
    final top = <(Account, String, double)>[];
    for (final a in open) {
      for (final e in l.balances(a.id).entries) {
        if (e.value != 0) top.add((a, e.key, e.value));
      }
    }
    final me = top.where((x) => x.$3 > 0).toList()..sort((a, b) => b.$3.compareTo(a.$3));
    final i = top.where((x) => x.$3 < 0).toList()..sort((a, b) => a.$3.compareTo(b.$3));
    Widget row((Account, String, double) x) => ListTile(
          leading: NameCircle(x.$1.name, size: 38),
          title: Text(x.$1.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          trailing: Text('${money(x.$3.abs())} ${x.$2}', style: TextStyle(fontWeight: FontWeight.w700, color: x.$3 > 0 ? kGreen : kRed)),
          onTap: () => openStatement(context, x.$1),
        );
    return [
      for (final e in t.entries)
        GroupCard(title: curName(e.key), children: [
          Padding(
            padding: EdgeInsets.all(14),
            child: Column(children: [
              _bar(e.value.toMe, e.value.iOwe),
              SizedBox(height: 12),
              Row(children: [
                Expanded(child: _num(tr('عنده لي'), e.value.toMe, kGreen)),
                Expanded(child: _num(tr('عندي له'), e.value.iOwe, kRed)),
                Expanded(child: _num(e.value.net >= 0 ? tr('الصافي لك') : tr('الصافي عليك'), e.value.net.abs(), toneOf(context))),
              ]),
            ]),
          ),
        ]),
      Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(children: [
          _stat(tr('عليهم لك'), '$owing', kGreen, Icons.call_received_rounded),
          SizedBox(width: 8),
          _stat(tr('لهم عليك'), '$owed', kRed, Icons.call_made_rounded),
          SizedBox(width: 8),
          _stat(tr('خالصة'), '$settled', kGoldDeep, Icons.verified_rounded),
        ]),
      ),
      if (me.isNotEmpty) GroupCard(title: tr('أكبر المبالغ التي لك'), children: [for (final x in me.take(5)) row(x)]),
      if (i.isNotEmpty) GroupCard(title: tr('أكبر المبالغ التي عليك'), children: [for (final x in i.take(5)) row(x)]),
      GroupCard(children: [
        Builder(builder: (_) {
          final y = DateTime.now().year;
          final f = <String, double>{};
          for (final e in l.entries.where((e) => e.forgiven && DateTime.fromMillisecondsSinceEpoch(e.date).year == y)) {
            f[e.cur] = (f[e.cur] ?? 0) + e.amount;
          }
          return GroupTile(
            icon: CupertinoIcons.heart_fill,
            color: const Color(0xFFAF52DE),
            title: tr('المسامحات'),
            subtitle: f.isEmpty ? tr('ما سامحتَ فيه، شهرًا بشهر وسنة بسنة') : tr('هذه السنة: {0}', [f.entries.map((e) => '${money(e.value)} ${curName(e.key)}').join(tr(' و'))]),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ForgivenScreen())),
          );
        }),
        GroupTile(
          icon: CupertinoIcons.calendar,
          color: const Color(0xFFFF3B30),
          title: tr('تقويم المواعيد'),
          subtitle: tr('مواعيد السداد والأقساط على أيام الشهر'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DuesCalendarScreen())),
        ),
      ]),
      Padding(
        padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: SoftButton(label: tr('تقرير إجمالي المبالغ PDF'), icon: Icons.picture_as_pdf_rounded, soft: true, onTap: () => _pdf(() => summaryPdf(), tr('تقرير إجمالي المبالغ'))),
      ),
    ];
  }

  Widget _num(String label, double v, Color c) => Column(children: [
        FittedBox(fit: BoxFit.scaleDown, child: Text(money(v), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c))),
        Text(label, style: TextStyle(fontSize: 12, color: mutedOf(context), fontWeight: FontWeight.w500)),
      ]);

  /// One bar split in two: green for what he is owed, red for what he owes.
  Widget _bar(double a, double b) {
    final sum = a + b;
    if (sum <= 0) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 14,
        child: Row(children: [
          if (a > 0) Expanded(flex: math.max(1, (a / sum * 1000).round()), child: Container(color: kGreen)),
          if (b > 0) Expanded(flex: math.max(1, (b / sum * 1000).round()), child: Container(color: kRed)),
        ]),
      ),
    );
  }

  List<Widget> _monthly(String cur) {
    final now = DateTime.now();
    final months = <(DateTime, double, double, int)>[];
    for (var k = 0; k < 12; k++) {
      final m = DateTime(now.year, now.month - k);
      final start = m.millisecondsSinceEpoch;
      final end = DateTime(m.year, m.month + 1).millisecondsSinceEpoch;
      double a = 0, b = 0;
      var n = 0;
      for (final e in l.entries) {
        if (e.cur != cur || e.date < start || e.date >= end || e.link != null) continue;
        n++;
        if (e.dir > 0) {
          a += e.amount;
        } else {
          b += e.amount;
        }
      }
      months.add((m, a, b, n));
    }
    final peak = months.fold<double>(0, (p, m) => math.max(p, math.max(m.$2, m.$3)));
    return [
      Padding(
        padding: EdgeInsets.fromLTRB(24, 10, 24, 4),
        child: Row(children: [
          Container(width: 10, height: 10, decoration: const BoxDecoration(color: kGreen, shape: BoxShape.circle)),
          SizedBox(width: 6),
          Text(tr('عنده لي (أعطيت)'), style: TextStyle(fontSize: 12.5, color: mutedOf(context), fontWeight: FontWeight.w500)),
          SizedBox(width: 16),
          Container(width: 10, height: 10, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
          SizedBox(width: 6),
          Text(tr('عندي له (أخذت)'), style: TextStyle(fontSize: 12.5, color: mutedOf(context), fontWeight: FontWeight.w500)),
        ]),
      ),
      GroupCard(children: [
        for (final m in months)
          Padding(
            padding: EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(children: [
              SizedBox(
                width: 86,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(kMonths[m.$1.month - 1], style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(tr('{0} • {1} قيد', [m.$1.year, m.$4]), style: TextStyle(fontSize: 11.5, color: mutedOf(context))),
                ]),
              ),
              Expanded(
                child: Column(children: [
                  _hbar(m.$2, peak, kGreen),
                  const SizedBox(height: 4),
                  _hbar(m.$3, peak, kRed),
                ]),
              ),
            ]),
          ),
      ]),
    ];
  }

  Widget _hbar(double v, double peak, Color c) => Row(children: [
        Expanded(
          child: LayoutBuilder(
            builder: (_, cs) => Align(
              alignment: AlignmentDirectional.centerStart,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                height: 10,
                width: peak <= 0 ? 0 : math.max(v > 0 ? 4.0 : 0.0, cs.maxWidth * v / peak),
                decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)),
              ),
            ),
          ),
        ),
        SizedBox(width: 70, child: Text(v == 0 ? '-' : money(v), textAlign: TextAlign.end, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: v == 0 ? mutedOf(context) : c))),
      ]);

  List<Widget> _groups() => [
        for (final g in l.groups)
          GroupCard(
            title: tr('{0} • {1} حساب', [g.name, l.accounts.where((a) => a.groupId == g.id && !a.archived).length]),
            action: IconButton(
              tooltip: 'PDF',
              icon: Icon(Icons.picture_as_pdf_rounded, color: toneOf(context), size: 22),
              onPressed: () => _pdf(() => summaryPdf(groupId: g.id, groupTitle: g.name), tr('تقرير {0}', [g.name])),
            ),
            children: [
              if (l.totals(groupId: g.id).isEmpty)
                ListTile(title: Text(tr('لا مبالغ معلّقة'), style: TextStyle(color: mutedOf(context))))
              else
                for (final e in l.totals(groupId: g.id).entries)
                  Padding(
                    padding: EdgeInsets.all(14),
                    child: Column(children: [
                      Row(children: [
                        Text(curName(e.key), style: const TextStyle(fontWeight: FontWeight.w700)),
                        Spacer(),
                        Text(tr('الصافي {0} {1}', [e.value.net >= 0 ? tr('لك') : tr('عليك'), money(e.value.net.abs())]),
                            style: TextStyle(fontWeight: FontWeight.w700, color: toneOf(context))),
                      ]),
                      SizedBox(height: 8),
                      _bar(e.value.toMe, e.value.iOwe),
                      SizedBox(height: 6),
                      Row(children: [
                        Text(tr('عنده لي {0}', [money(e.value.toMe)]), style: const TextStyle(color: kGreen, fontWeight: FontWeight.w600, fontSize: 13)),
                        Spacer(),
                        Text(tr('عندي له {0}', [money(e.value.iOwe)]), style: const TextStyle(color: kRed, fontWeight: FontWeight.w600, fontSize: 13)),
                      ]),
                    ]),
                  ),
            ],
          ),
      ];

  List<Widget> _moves() {
    final k = normName(_q.text);
    final es = l.entries.where((e) {
      if (k.isEmpty) return true;
      final a = l.account(e.acc);
      return normName(e.note).contains(k) || (a != null && normName(a.name).contains(k));
    }).toList()
      ..sort((a, b) => b.date != a.date ? b.date.compareTo(a.date) : b.created.compareTo(a.created));
    return [
      Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: TextField(
          controller: _q,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: tr('ابحث في كل الحركات'), prefixIcon: Icon(Icons.search_rounded)),
        ),
      ),
      GroupCard(
        title: k.isEmpty ? tr('آخر الحركات') : tr('{0} نتيجة', [es.length]),
        children: [
          for (final e in es.take(150))
            ListTile(
              onTap: () => openEntry(context, edit: e),
              leading: NameCircle(l.account(e.acc)?.name ?? '?', size: 38),
              title: Text(l.account(e.acc)?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${dateText(DateTime.fromMillisecondsSinceEpoch(e.date))}${e.note.isEmpty ? '' : ' • ${e.note}'}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${e.dir > 0 ? '+' : '−'}${money(e.amount)}', style: TextStyle(fontWeight: FontWeight.w700, color: e.dir > 0 ? kGreen : kRed)),
                Text(curName(e.cur), style: TextStyle(fontSize: 11, color: mutedOf(context))),
              ]),
            ),
        ],
      ),
    ];
  }
}
