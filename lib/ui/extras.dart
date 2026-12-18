import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/export.dart' show shareOrigin;
import '../services/perks.dart';
import 'kit.dart';
import 'statement.dart' show openStatement;

// ───────────────────────── «سامح في الباقي» ─────────────────────────

/// He lets go of what is left of a debt: the account closes with a line of its own kind,
/// which is never counted as a payment and is gathered in «المسامحات».
Future<void> forgiveFlow(BuildContext context, Account a) async {
  final l = Ledger.I;
  final left = l.balances(a.id).entries.where((e) => e.value > 0).toList();
  if (left.isEmpty) {
    toast(context, tr('ليس عنده لك شيء تسامحه فيه'));
    return;
  }
  final what = left.map((e) => '${money(e.value)} ${curName(e.key)}').join(tr(' و'));
  final ok = await confirm(
      context,
      tr('سامح في الباقي'),
      tr('يُغلق ما بقي عند {0} ({1}) بقيد «مسامحة»، ولا يُحسب كأنه دفعه. ويُجمع في «المسامحات» في التقارير.', [a.name, what]),
      yes: tr('سامحه'));
  if (!ok || !context.mounted) return;
  l.forgive(a.id);
  HapticFeedback.mediumImpact();
  toast(context, tr('سامحتَ {0} في {1}', [a.name, what]));
}

/// «المسامحات»: what he let go of, month by month and year by year, and to whom.
class ForgivenScreen extends StatefulWidget {
  const ForgivenScreen({super.key});
  @override
  State<ForgivenScreen> createState() => _ForgivenScreenState();
}

class _ForgivenScreenState extends State<ForgivenScreen> {
  int _year = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) {
        final all = l.entries.where((e) => e.forgiven).toList()..sort((a, b) => b.date.compareTo(a.date));
        final years = {for (final e in all) DateTime.fromMillisecondsSinceEpoch(e.date).year, DateTime.now().year}.toList()..sort((a, b) => b.compareTo(a));
        final inYear = all.where((e) => DateTime.fromMillisecondsSinceEpoch(e.date).year == _year).toList();
        Map<String, double> sum(Iterable<Entry> x) {
          final m = <String, double>{};
          for (final e in x) {
            m[e.cur] = (m[e.cur] ?? 0) + e.amount;
          }
          return m;
        }

        final now = DateTime.now();
        final thisMonth = sum(all.where((e) {
          final d = DateTime.fromMillisecondsSinceEpoch(e.date);
          return d.year == now.year && d.month == now.month;
        }));
        final yearSum = sum(inYear);
        final months = <int, List<Entry>>{};
        for (final e in inYear) {
          months.putIfAbsent(DateTime.fromMillisecondsSinceEpoch(e.date).month, () => []).add(e);
        }
        String text(Map<String, double> m) => m.isEmpty ? '0' : m.entries.map((e) => '${money(e.value)} ${curName(e.key)}').join('\n');
        final muted = mutedOf(context);
        return Scaffold(
          appBar: AppBar(title: Text(tr('المسامحات'))),
          body: ListView(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Row(children: [
                  Expanded(child: _Stat(title: tr('هذا الشهر'), value: text(thisMonth), color: const Color(0xFFAF52DE))),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat(title: tr('سنة {0}', [_year]), value: text(yearSum), color: const Color(0xFF34C759))),
                ]),
              ),
              if (years.length > 1)
                Pills<int>(scroll: true, values: years, selected: _year, label: (y) => '$y', onChanged: (y) => setState(() => _year = y)),
              if (inYear.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(36),
                  child: Text(tr('لم تسامح أحدًا في هذه السنة.\nمن كشف أي زبون: «المزيد» ثم «سامح في الباقي».'),
                      textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.8, fontSize: 14.5)),
                )
              else
                for (final m in (months.keys.toList()..sort((a, b) => b.compareTo(a))))
                  GroupCard(
                    title: monthText(DateTime(_year, m)),
                    action: Text(text(sum(months[m]!)).replaceAll('\n', '  •  '), style: TextStyle(color: muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    children: [
                      for (final e in months[m]!)
                        Builder(builder: (_) {
                          final a = l.account(e.acc);
                          return GroupTile(
                            icon: CupertinoIcons.heart_fill,
                            color: const Color(0xFFAF52DE),
                            title: a?.name ?? tr('حساب محذوف'),
                            subtitle: dateText(DateTime.fromMillisecondsSinceEpoch(e.date)),
                            trailing: Text('${money(e.amount)} ${curName(e.cur)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                            onTap: a == null ? null : () => openStatement(context, a),
                          );
                        }),
                    ],
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  final String title, value;
  final Color color;
  const _Stat({required this.title, required this.value, required this.color});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconSquare(CupertinoIcons.heart_fill, size: 28, color: color),
            const SizedBox(width: 8),
            Text(title, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600, fontSize: 13)),
          ]),
          const SizedBox(height: 10),
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.35)),
        ]),
      );
}

// ───────────────────────── the receipt as a picture ─────────────────────────

/// A neat receipt of one line as a picture, with the shop's name, to send to the customer.
Future<void> shareReceipt(BuildContext context, Entry e) async {
  final l = Ledger.I;
  final a = l.account(e.acc);
  if (a == null) return;
  var run = 0.0;
  for (final x in l.entriesOf(a.id).where((x) => x.cur == e.cur)) {
    run += x.signed;
    if (x.id == e.id) break;
  }
  final png = await _receiptPng(a, e, run);
  final n = '${tr('إيصال')} ${a.name}.png'.replaceAll(RegExp(r'[\\/:*?"<>|#&]'), ' ');
  await Share.shareXFiles([XFile.fromData(png, mimeType: 'image/png', name: n)], fileNameOverrides: [n], sharePositionOrigin: shareOrigin());
}

Future<Uint8List> _receiptPng(Account a, Entry e, double run) async {
  const w = 1080.0, h = 1350.0;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, const Rect.fromLTWH(0, 0, w, h));
  final rtl = uiRtl;
  final dir = rtl ? TextDirection.rtl : TextDirection.ltr;
  const paper = Color(0xFFFFFFFF), ink = Color(0xFF1C1C1E), muted = Color(0xFF8E8E93), gold = Color(0xFFB08A3A);
  final paid = e.dir < 0;
  final tone = e.forgiven ? const Color(0xFFAF52DE) : (paid ? const Color(0xFF34C759) : const Color(0xFFFF9500));

  c.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFFF2F2F7));
  final card = RRect.fromRectAndRadius(const Rect.fromLTWH(70, 90, w - 140, h - 180), const Radius.circular(56));
  c.drawRRect(card.shift(const Offset(0, 14)), Paint()
    ..color = const Color(0x22000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30));
  c.drawRRect(card, Paint()..color = paper);

  double y = 150;
  void text(String s, double size, Color color, {FontWeight weight = FontWeight.w600, double gap = 18, TextAlign align = TextAlign.center}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: kFont, fontSize: size, color: color, fontWeight: weight, height: 1.3)),
      textDirection: dir,
      textAlign: align,
      maxLines: 3,
      ellipsis: '…',
    )..layout(minWidth: w - 260, maxWidth: w - 260);
    tp.paint(c, Offset(130, y));
    y += tp.height + gap;
  }

  void line() {
    final p = Paint()
      ..color = const Color(0x1F3C3C43)
      ..strokeWidth = 2;
    for (var x = 130.0; x < w - 130; x += 22) {
      c.drawLine(Offset(x, y), Offset(x + 11, y), p);
    }
    y += 40;
  }

  final shop = Perks.I.shopName.trim();
  // the mark at the top: a round badge in the line's colour
  c.drawCircle(Offset(w / 2, y + 60), 60, Paint()..color = tone.withValues(alpha: 0.14));
  final icon = e.forgiven ? CupertinoIcons.heart_fill : (paid ? CupertinoIcons.checkmark_alt : CupertinoIcons.doc_text_fill);
  final ip = TextPainter(
    text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontSize: 64, fontFamily: icon.fontFamily, package: icon.fontPackage, color: tone)),
    textDirection: TextDirection.ltr,
  )..layout();
  ip.paint(c, Offset(w / 2 - ip.width / 2, y + 60 - ip.height / 2));
  y += 150;
  text(shop.isEmpty ? tr('دفتر الحسابات الذكي') : shop, 46, ink, weight: FontWeight.w700, gap: 6);
  text(e.forgiven ? tr('إشعار مسامحة') : (paid ? tr('إيصال استلام') : tr('إشعار قيد')), 32, gold, gap: 46);
  text('${money(e.amount)} ${curName(e.cur)}', 96, tone, weight: FontWeight.w700, gap: 10);
  text(paid ? tr('استلمنا من {0}', [a.name]) : (e.forgiven ? tr('سامحنا {0}', [a.name]) : tr('قيد على {0}', [a.name])), 38, ink, gap: 40);
  line();
  final d = DateTime.fromMillisecondsSinceEpoch(e.date);
  text('${dateText(d)}  •  ${timeText(d)}', 32, muted, gap: 14);
  if (e.note.isNotEmpty) text(e.note, 34, ink, gap: 14);
  line();
  text(tr('الرصيد بعد هذه الحركة'), 30, muted, gap: 6);
  text(run.abs() < 0.005 ? tr('الحساب خالص') : '${money(run.abs())} ${curName(e.cur)} ${run > 0 ? tr('عليه') : tr('له')}', 44, run > 0 ? const Color(0xFFFF3B30) : const Color(0xFF34C759),
      weight: FontWeight.w700, gap: 30);
  y = h - 190;
  text(tr('دفتر الحسابات الذكي'), 26, muted, gap: 0);

  final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  return bd!.buffer.asUint8List();
}

// ───────────────────────── the dues calendar ─────────────────────────

/// «تقويم المواعيد»: each day of the month with its dues, late ones in red.
class DuesCalendarScreen extends StatefulWidget {
  const DuesCalendarScreen({super.key});
  @override
  State<DuesCalendarScreen> createState() => _DuesCalendarScreenState();
}

class _DuesCalendarScreenState extends State<DuesCalendarScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _day = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

  static const _wd = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final open = l.reminders.where((r) => l.account(r.acc) != null).toList();
        List<Reminder> on(DateTime d) => open.where((r) {
              final x = DateTime.fromMillisecondsSinceEpoch(r.date);
              return x.year == d.year && x.month == d.month && x.day == d.day;
            }).toList();
        final first = DateTime(_month.year, _month.month, 1);
        final days = DateTime(_month.year, _month.month + 1, 0).day;
        final lead = (first.weekday - 1) % 7; // Monday first
        final dark = isDark(context);
        final picked = on(_day)..sort((a, b) => a.date.compareTo(b.date));
        final monthSum = <String, double>{};
        for (final r in open.where((r) {
          final x = DateTime.fromMillisecondsSinceEpoch(r.date);
          return x.year == _month.year && x.month == _month.month && !r.done && r.amount != null;
        })) {
          final cur = r.cur ?? l.defaultCur;
          monthSum[cur] = (monthSum[cur] ?? 0) + r.amount!;
        }
        return Scaffold(
          appBar: AppBar(title: Text(tr('تقويم المواعيد'))),
          body: ListView(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
            children: [
              GroupCard(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                  child: Column(children: [
                    Row(children: [
                      IconButton(
                          icon: Icon(uiRtl ? CupertinoIcons.chevron_right : CupertinoIcons.chevron_left),
                          onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1))),
                      Expanded(child: Text(monthText(_month), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                      IconButton(
                          icon: Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right),
                          onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1))),
                    ]),
                    Row(children: [
                      for (final d in (Ledger.I.lang == 'ar' ? _wd : ['M', 'T', 'W', 'T', 'F', 'S', 'S']))
                        Expanded(child: Text(d, textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600, fontSize: 12.5))),
                    ]),
                    const SizedBox(height: 6),
                    GridView.count(
                      crossAxisCount: 7,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio: 0.9,
                      children: [
                        for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                        for (var dd = 1; dd <= days; dd++)
                          Builder(builder: (_) {
                            final d = DateTime(_month.year, _month.month, dd);
                            final rs = on(d);
                            final undone = rs.where((r) => !r.done).toList();
                            final late = undone.isNotEmpty && d.isBefore(today);
                            final sel = d == _day;
                            final isToday = d == today;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _day = d);
                              },
                              child: Container(
                                margin: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: sel ? inkOf(context) : (isToday ? inkOf(context).withValues(alpha: 0.08) : Colors.transparent),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Text('$dd',
                                      style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: isToday || sel ? FontWeight.w700 : FontWeight.w500,
                                          color: sel ? (dark ? Colors.black : Colors.white) : (dark ? Colors.white : const Color(0xFF1C1C1E)))),
                                  const SizedBox(height: 3),
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: rs.isEmpty
                                          ? Colors.transparent
                                          : (sel ? (dark ? Colors.black : Colors.white) : (late ? const Color(0xFFFF3B30) : (undone.isEmpty ? const Color(0xFF34C759) : const Color(0xFFFF9500)))),
                                    ),
                                  ),
                                ]),
                              ),
                            );
                          }),
                      ],
                    ),
                  ]),
                ),
              ]),
              if (monthSum.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                  child: Text(tr('مستحق في هذا الشهر: {0}', [monthSum.entries.map((e) => '${money(e.value)} ${curName(e.key)}').join(tr(' و'))]),
                      style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600, fontSize: 13)),
                ),
              GroupCard(
                title: _day == today ? tr('اليوم') : dateText(_day),
                children: picked.isEmpty
                    ? [
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(tr('لا مواعيد في هذا اليوم'), textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context))),
                        )
                      ]
                    : [
                        for (final r in picked)
                          Builder(builder: (_) {
                            final a = l.account(r.acc)!;
                            final late = !r.done && DateTime.fromMillisecondsSinceEpoch(r.date).isBefore(today);
                            return GroupTile(
                              icon: r.done ? CupertinoIcons.checkmark_alt : (late ? CupertinoIcons.exclamationmark : CupertinoIcons.calendar),
                              color: r.done ? const Color(0xFF34C759) : (late ? kRed : const Color(0xFFFF9500)),
                              title: a.name,
                              subtitle: [if (r.note.isNotEmpty) r.note, if (r.done) tr('تم'), if (late) tr('متأخر')].join(' • '),
                              trailing: r.amount == null
                                  ? null
                                  : Text('${money(r.amount!)} ${curName(r.cur ?? l.defaultCur)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                              onTap: () => openStatement(context, a),
                            );
                          }),
                      ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── budgets and repeating lines of the box ─────────────────────────

/// «الميزانية الشهرية»: the most he wants to spend each month on each kind.
class BudgetsScreen extends StatelessWidget {
  final List<String> kinds;
  const BudgetsScreen({super.key, required this.kinds});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(tr('الميزانية الشهرية'))),
        body: ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
              child: Text(tr('حدّد ما تريد أن تصرفه كل شهر على كل نوع، بـ{0}. ينبّهك الدفتر حين تقترب منه، ويظهر شريطه في الصندوق.', [curName(l.defaultCur)]),
                  style: TextStyle(color: mutedOf(context), height: 1.6, fontSize: 13.5)),
            ),
            GroupCard(children: [
              for (final k in kinds.where((k) => k != 'تحويل'))
                GroupTile(
                  icon: kindIconOf(k),
                  color: kindColorOf(k),
                  title: tr(k),
                  subtitle: l.budgets[k] == null ? tr('بلا حد') : '${money(l.budgets[k]!)} ${curName(l.defaultCur)}',
                  onTap: () async {
                    final t = await askText(context, tr('ميزانية {0} في الشهر', [tr(k)]),
                        initial: l.budgets[k] == null ? '' : money(l.budgets[k]!).replaceAll(',', ''),
                        hint: tr('اتركه فارغًا لإلغائه'),
                        type: const TextInputType.numberWithOptions(decimal: true));
                    if (t == null) return;
                    final v = double.tryParse(westDigits(t.trim()).replaceAll(',', ''));
                    if (v == null || v <= 0) {
                      l.budgets.remove(k);
                    } else {
                      l.budgets[k] = v;
                    }
                    l.touch();
                  },
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Set by the box: the icon and colour of a kind, so this file needs nothing of it.
IconData Function(String) kindIconOf = (_) => CupertinoIcons.circle_grid_3x3_fill;
Color Function(String) kindColorOf = (_) => const Color(0xFF8E8E93);

/// What was spent this month on [kind] in the default currency, and a word when it nears its budget.
String? budgetWord(String kind) {
  final l = Ledger.I;
  final b = l.budgets[kind];
  if (b == null) return null;
  final now = DateTime.now();
  final from = DateTime(now.year, now.month).millisecondsSinceEpoch;
  final spent = l.cash.where((c) => !c.income && c.xfer.isEmpty && c.cat == kind && c.cur == l.defaultCur && c.date >= from).fold(0.0, (s, c) => s + c.amount);
  if (spent >= b) return tr('تجاوزتَ ميزانية {0}: {1} من {2}', [tr(kind), money(spent), money(b)]);
  if (spent >= b * 0.8) return tr('اقتربتَ من ميزانية {0}: {1} من {2}', [tr(kind), money(spent), money(b)]);
  return null;
}

/// «الصرف المتكرر»: lines that write themselves each month (rent, a subscription, a salary).
class RepeatsScreen extends StatelessWidget {
  final Future<void> Function(BuildContext, Repeat?) edit;
  const RepeatsScreen({super.key, required this.edit});
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(tr('الصرف المتكرر')), actions: [
          IconButton(tooltip: tr('أضف'), icon: const Icon(CupertinoIcons.plus), onPressed: () => edit(context, null)),
        ]),
        body: ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
              child: Text(tr('مثل الإيجار والاشتراكات والراتب: تُكتب في الصندوق وحدها كل شهر في يومها.'),
                  style: TextStyle(color: mutedOf(context), height: 1.6, fontSize: 13.5)),
            ),
            if (l.repeats.isEmpty)
              Padding(
                padding: const EdgeInsets.all(30),
                child: SoftButton(label: tr('أضف صرفًا متكررًا'), icon: CupertinoIcons.repeat, onTap: () => edit(context, null)),
              )
            else
              GroupCard(children: [
                for (final r in l.repeats)
                  GroupTile(
                    icon: kindIconOf(r.cat),
                    color: r.income ? const Color(0xFF34C759) : kindColorOf(r.cat),
                    title: r.note.isNotEmpty ? r.note : (r.who.isNotEmpty ? r.who : tr(r.cat)),
                    subtitle: tr('كل شهر يوم {0} • {1}', [r.day, r.income ? tr('دخل') : tr('صرف')]),
                    trailing: Text('${r.income ? '+' : '−'}${money(r.amount)} ${curName(r.cur)}',
                        style: TextStyle(fontWeight: FontWeight.w700, color: r.income ? const Color(0xFF34C759) : const Color(0xFFFF3B30))),
                    onTap: () => edit(context, r),
                  ),
              ]),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── tables for Excel ─────────────────────────

String _q(String s) => '"${s.replaceAll('"', '""')}"';

Future<void> _shareCsv(String body, String name) async {
  final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(body)]);
  final n = '${name.replaceAll(RegExp(r'[\\/:*?"<>|#&]'), ' ')}.csv';
  await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'text/csv', name: n)], fileNameOverrides: [n], sharePositionOrigin: shareOrigin());
}

/// The box, line by line, with what was left in each box after it: a table Excel opens.
Future<void> shareCashCsv(String Function(String) boxName) async {
  final l = Ledger.I;
  final b = StringBuffer();
  b.writeln([tr('التاريخ'), tr('الوقت'), tr('النوع'), tr('التصنيف'), tr('لمن / ممن'), tr('الخزنة'), tr('الوصف'), tr('دخل'), tr('صرف'), tr('العملة'), tr('الباقي في الخزنة')]
      .map(_q)
      .join(','));
  final lines = List.of(l.cash)..sort((a, b) => a.date.compareTo(b.date));
  final run = <String, double>{};
  for (final c in lines) {
    final k = '${c.box}|${c.cur}';
    run[k] = (run[k] ?? 0) + (c.income ? c.amount : -c.amount);
    final d = DateTime.fromMillisecondsSinceEpoch(c.date);
    b.writeln([
      _q(dateText(d)),
      _q(timeText(d)),
      _q(c.xfer.isNotEmpty ? tr('تحويل') : (c.income ? tr('دخل') : tr('صرف'))),
      _q(tr(c.cat)),
      _q(c.who),
      _q(boxName(c.box)),
      _q(c.note),
      c.income ? c.amount.toString() : '',
      c.income ? '' : c.amount.toString(),
      _q(c.cur),
      run[k]!.toStringAsFixed(2),
    ].join(','));
  }
  await _shareCsv(b.toString(), tr('الصندوق'));
}

/// Every account with what he owes and what is owed to him, in each currency.
Future<void> shareBookCsv() async {
  final l = Ledger.I;
  final b = StringBuffer();
  b.writeln([tr('الاسم'), tr('المجموعة'), tr('الرقم'), tr('العملة'), tr('عنده لي'), tr('عندي له'), tr('عدد القيود'), tr('آخر حركة')].map(_q).join(','));
  for (final a in l.accounts.where((a) => !a.archived)) {
    final bal = l.balances(a.id).entries.where((e) => e.value != 0).toList();
    final last = dateText(DateTime.fromMillisecondsSinceEpoch(l.lastMove(a.id)));
    if (bal.isEmpty) {
      b.writeln([_q(a.name), _q(l.group(a.groupId)?.name ?? ''), _q(a.phone), _q(curName(a.cur)), '0', '0', l.countOf(a.id), _q(last)].join(','));
    }
    for (final e in bal) {
      b.writeln([
        _q(a.name),
        _q(l.group(a.groupId)?.name ?? ''),
        _q(a.phone),
        _q(curName(e.key)),
        e.value > 0 ? e.value.toStringAsFixed(2) : '0',
        e.value < 0 ? (-e.value).toStringAsFixed(2) : '0',
        l.countOf(a.id),
        _q(last),
      ].join(','));
    }
  }
  await _shareCsv(b.toString(), tr('الحسابات'));
}
