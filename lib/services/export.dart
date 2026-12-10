import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' show WidgetsBinding, Rect;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'perks.dart';
import 'plus.dart';

/// One line of a statement as it is written out: the line itself and the balance after it.
class StatementLine {
  final Entry e;
  final double run;
  const StatementLine(this.e, this.run);
}

/// The lines of an account in one currency, oldest first, each with the balance after it.
List<StatementLine> statementLines(String acc, String cur, {int? from, int? to}) {
  var run = 0.0;
  final out = <StatementLine>[];
  for (final e in Ledger.I.entriesOf(acc)) {
    if (e.cur != cur) continue;
    run += e.signed;
    if (from != null && e.date < from) continue;
    if (to != null && e.date > to) continue;
    out.add(StatementLine(e, run));
  }
  return out;
}

String _safeName(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|#&]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

pw.Font? _reg, _bold;
Future<void> _fonts() async {
  _reg ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal-Regular.ttf'));
  _bold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal-Bold.ttf'));
}

const _green = PdfColor.fromInt(0xFF2E8B63);
const _red = PdfColor.fromInt(0xFFC23B3B);
const _head = PdfColor.fromInt(0xFFF3ECDC);
const _line = PdfColor.fromInt(0xFFD9D2C3);

/// PDF files are written in Arabic or in a language of Latin letters (their font carries no others);
/// any other language of the app gets them in English.
String get _pl => const ['ar', 'en', 'tr', 'fr', 'id'].contains(Ledger.I.lang) ? Ledger.I.lang : 'en';
bool get _prtl => _pl == 'ar';
pw.TextDirection get _pdir => _prtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;

pw.Widget _t(String s, {double size = 10.5, bool bold = false, PdfColor? color, pw.TextAlign? align}) => pw.Text(s,
    textDirection: _pdir,
    textAlign: align ?? (_prtl ? pw.TextAlign.right : pw.TextAlign.left),
    style: pw.TextStyle(font: bold ? _bold : _reg, fontSize: size, color: color ?? PdfColors.black));

pw.Widget _cell(String s, {bool bold = false, PdfColor? color, bool center = false, PdfColor? bg}) => pw.Container(
      color: bg,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: _t(s, bold: bold, color: color, align: center ? pw.TextAlign.center : null),
    );

/// The look the statement is written in now (the member's chosen one, or the classic).
StatementStyle _st = Perks.builtIn.first;
PdfColor get _ink => PdfColor.fromInt(_st.color);
PdfColor _soft(double a) {
  final c = _st.color;
  double m(int v) => (255 - (255 - v) * a) / 255;
  return PdfColor(m((c >> 16) & 0xFF), m((c >> 8) & 0xFF), m(c & 0xFF));
}

/// A table whose columns are given right to left, as they are read; it is laid out left to right.
pw.Widget _table(List<String> heads, List<List<pw.Widget>> rows, Map<int, pw.TableColumnWidth> widths) {
  final n = heads.length;
  final w = _prtl ? <int, pw.TableColumnWidth>{for (final e in widths.entries) n - 1 - e.key: e.value} : widths;
  final line = _st.id == 'classic' ? _line : _soft(0.35);
  return pw.Directionality(
    textDirection: pw.TextDirection.ltr,
    child: pw.Table(
      border: _st.grid
          ? pw.TableBorder.all(color: line, width: 0.6)
          : pw.TableBorder(horizontalInside: pw.BorderSide(color: line, width: 0.5), bottom: pw.BorderSide(color: line, width: 0.6)),
      columnWidths: w,
      children: [
        pw.TableRow(
            repeat: true,
            decoration: pw.BoxDecoration(color: _st.id == 'classic' ? _head : _soft(0.14)),
            children: [for (final h in (_prtl ? heads.reversed : heads)) _cell(h, bold: true, center: true, color: _st.id == 'classic' ? null : _ink)]),
        for (var i = 0; i < rows.length; i++)
          pw.TableRow(
              decoration: _st.zebra && i.isOdd ? pw.BoxDecoration(color: _soft(0.06)) : null,
              children: _prtl ? rows[i].reversed.toList() : rows[i]),
      ],
    ),
  );
}

pw.Widget _footer(pw.Context c) {
  final now = DateTime.now();
  final owner = (Perks.I.printShop.isNotEmpty ? Perks.I.printShop : Ledger.I.ownerName).trim();
  final note = _st.footer.trim();
  return pw.Container(
    padding: pw.EdgeInsets.only(top: 6),
    decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _st.id == 'classic' ? _line : _soft(0.4), width: 0.6))),
    child: pw.Column(children: [
      if (note.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: _t(note, size: 9, color: _ink, align: pw.TextAlign.center)),
      pw.Directionality(
        textDirection: pw.TextDirection.ltr,
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          _t('${c.pageNumber} / ${c.pagesCount}   ${dateText(now)}', size: 8.5, color: PdfColors.grey700, align: pw.TextAlign.left),
          _t(owner.isEmpty ? tr('دفتر الحسابات الذكي') : tr('{0}  •  دفتر الحسابات الذكي', [owner]), size: 8.5, color: PdfColors.grey700),
        ]),
      ),
    ]),
  );
}

/// The head of the page, in the look's own manner, with the shop's logo, name and line when he set them.
pw.Widget _title(String title, String sub) {
  final logo = Perks.I.printLogo;
  final shop = Perks.I.printShop;
  final line = Perks.I.printLine;
  final img = logo == null ? null : pw.MemoryImage(logo);
  pw.Widget brand({bool light = false}) => pw.Column(
        crossAxisAlignment: _st.logoAt == 1 ? pw.CrossAxisAlignment.center : pw.CrossAxisAlignment.start,
        children: [
          if (shop.isNotEmpty) _t(shop, size: 13, bold: true, color: light ? PdfColors.white : _ink, align: _st.logoAt == 1 ? pw.TextAlign.center : null),
          if (line.isNotEmpty) _t(line, size: 8.5, color: light ? PdfColors.white : PdfColors.grey700, align: _st.logoAt == 1 ? pw.TextAlign.center : null),
        ],
      );
  final words = pw.Column(children: [
    _t(title, size: 16, bold: true, color: _st.head == 1 ? PdfColors.white : _ink, align: pw.TextAlign.center),
    if (sub.isNotEmpty) pw.SizedBox(height: 3),
    if (sub.isNotEmpty) _t(sub, size: 9.5, color: _st.head == 1 ? PdfColors.white : PdfColors.grey700, align: pw.TextAlign.center),
  ]);
  final hasBrand = img != null || shop.isNotEmpty || line.isNotEmpty;
  // the shop's strip: logo and name, at the start, the middle or the end
  pw.Widget? strip;
  if (hasBrand && _st.head != 3) {
    final parts = <pw.Widget>[
      if (img != null) pw.Container(height: 46, width: 90, alignment: pw.Alignment.center, child: pw.Image(img, fit: pw.BoxFit.contain)),
      if (img != null && (shop.isNotEmpty || line.isNotEmpty)) pw.SizedBox(width: 10),
      if (shop.isNotEmpty || line.isNotEmpty) brand(light: _st.head == 1),
    ];
    strip = _st.logoAt == 1
        ? pw.Column(children: [
            if (img != null) pw.Container(height: 50, alignment: pw.Alignment.center, child: pw.Image(img, fit: pw.BoxFit.contain)),
            if (shop.isNotEmpty || line.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: brand(light: _st.head == 1)),
          ])
        : pw.Directionality(
            textDirection: _pdir,
            child: pw.Row(
                mainAxisAlignment: _st.logoAt == 2 ? pw.MainAxisAlignment.end : pw.MainAxisAlignment.start,
                children: _st.logoAt == 2 ? parts.reversed.toList() : parts),
          );
  }
  switch (_st.head) {
    case 1: // a band of colour
      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        padding: const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        decoration: pw.BoxDecoration(color: _ink, borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Column(children: [if (strip != null) strip, if (strip != null) pw.SizedBox(height: 8), words]),
      );
    case 2: // a quiet line
      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: 1.6))),
        child: pw.Column(children: [if (strip != null) strip, if (strip != null) pw.SizedBox(height: 8), words]),
      );
    case 3: // the logo large in the middle
      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        child: pw.Column(children: [
          if (img != null) pw.Container(height: 70, alignment: pw.Alignment.center, child: pw.Image(img, fit: pw.BoxFit.contain)),
          if (shop.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: _t(shop, size: 14, bold: true, color: _ink, align: pw.TextAlign.center)),
          if (line.isNotEmpty) _t(line, size: 8.5, color: PdfColors.grey700, align: pw.TextAlign.center),
          pw.Container(margin: const pw.EdgeInsets.symmetric(vertical: 8), height: 1.2, width: 120, color: _ink),
          words,
        ]),
      );
    default: // a framed title
      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _ink, width: 1), borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Column(children: [if (strip != null) strip, if (strip != null) pw.SizedBox(height: 8), words]),
      );
  }
}

/// The statement of one account as a PDF: a table for each currency, its totals and the balance in words.
Future<Uint8List> statementPdf(Account a, {int? from, int? to, StatementStyle? style}) async {
  await _fonts();
  await Perks.I.load();
  final l = Ledger.I;
  trLangOverride = _pl;
  _st = style ?? Perks.I.current;
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: _reg, bold: _bold));
  final curs = l.entriesOf(a.id).map((e) => e.cur).toSet().toList();
  final period = (from == null && to == null)
      ? tr('كل الحركات')
      : tr('من {0} إلى {1}', [from == null ? tr('البداية') : dateText(DateTime.fromMillisecondsSinceEpoch(from)), dateText(DateTime.fromMillisecondsSinceEpoch(to ?? DateTime.now().millisecondsSinceEpoch))]);
  // the pictures of the receipts kept with the lines, put at the end of the statement
  final shots = <(Entry, Uint8List)>[];
  for (final e in l.entriesOf(a.id)) {
    if (e.photo == null || shots.length >= 24) continue;
    if (from != null && e.date < from) continue;
    if (to != null && e.date > to) continue;
    final b = await Photos.get(e.id);
    if (b != null) shots.add((e, b));
  }
  if (_st.printed) {
    _printed(doc, a, curs, period, shots, from, to);
    try {
      return await doc.save();
    } finally {
      trLangOverride = null;
    }
  }
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 24),
    textDirection: _pdir,
    footer: _footer,
    build: (c) {
      final out = <pw.Widget>[_title('${_st.titleOrUsual}: ${a.name}', period)];
      void receipts() {
        if (shots.isEmpty) return;
        out.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 10, bottom: 8), child: _t(tr('صور الإيصالات'), bold: true, size: 12.5, color: _ink)));
        out.add(pw.Wrap(spacing: 10, runSpacing: 10, children: [
          for (final x in shots)
            pw.Container(
              width: 160,
              padding: const pw.EdgeInsets.all(4),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.6), borderRadius: pw.BorderRadius.circular(6)),
              child: pw.Column(children: [
                pw.Container(height: 150, alignment: pw.Alignment.center, child: pw.Image(pw.MemoryImage(x.$2), fit: pw.BoxFit.contain)),
                pw.SizedBox(height: 3),
                _t('${dateText(DateTime.fromMillisecondsSinceEpoch(x.$1.date))}  •  ${money(x.$1.amount)} ${curName(x.$1.cur)}', size: 8.5, align: pw.TextAlign.center),
              ]),
            ),
        ]));
      }
      if (curs.isEmpty) out.add(_t(tr('لا توجد حركات في هذا الحساب.'), align: pw.TextAlign.center));
      for (final cur in curs) {
        final lines = statementLines(a.id, cur, from: from, to: to);
        if (lines.isEmpty) continue;
        double toMe = 0, iOwe = 0;
        final rows = <List<pw.Widget>>[];
        for (final s in lines) {
          final d = DateTime.fromMillisecondsSinceEpoch(s.e.date);
          if (s.e.dir > 0) {
            toMe += s.e.amount;
          } else {
            iOwe += s.e.amount;
          }
          rows.add([
            _cell(dateText(d), center: true),
            _cell(s.e.note.isEmpty ? '-' : s.e.note),
            _cell(s.e.dir > 0 ? money(s.e.amount) : '', center: true, color: _green),
            _cell(s.e.dir < 0 ? money(s.e.amount) : '', center: true, color: _red),
            _cell(money(s.run, sign: true), center: true, bold: true),
          ]);
        }
        rows.add([
          _cell(''),
          _cell(tr('إجمالي العمليات'), bold: true),
          _cell(money(toMe), center: true, bold: true, color: _green),
          _cell(money(iOwe), center: true, bold: true, color: _red),
          _cell(''),
        ]);
        final bal = lines.last.run;
        if (curs.length > 1) out.add(pw.Padding(padding: pw.EdgeInsets.only(bottom: 6, top: 6), child: _t(tr('العملة: {0}', [cur]), bold: true, size: 12)));
        out.add(_table(
          [_st.col('date'), _st.col('note'), _st.col('toMe'), _st.col('iOwe'), _st.col('run')],
          rows,
          {0: const pw.FixedColumnWidth(70), 1: const pw.FlexColumnWidth(3), 2: const pw.FixedColumnWidth(66), 3: const pw.FixedColumnWidth(66), 4: const pw.FixedColumnWidth(70)},
        ));
        if (!_st.words) {
          out.add(pw.SizedBox(height: 14));
          continue;
        }
        out.add(pw.Container(
          margin: pw.EdgeInsets.only(top: 8, bottom: 14),
          padding: pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: pw.BoxDecoration(color: bal >= 0 ? const PdfColor.fromInt(0xFFE8F4EE) : const PdfColor.fromInt(0xFFF8E6E6), borderRadius: pw.BorderRadius.circular(6)),
          child: _t(
              bal == 0 ? tr('الرصيد: الحساب خالص') : tr('الرصيد: {0} {1} {2}', [bal > 0 ? tr('عنده لي') : tr('عندي له'), money(bal.abs()), cur]),
              bold: true,
              size: 12,
              color: bal >= 0 ? _green : _red,
              align: pw.TextAlign.center),
        ));
      }
      receipts();
      if (a.confirmedAt != null) {
        out.add(_t(tr('صادق الطرف الآخر على الرصيد بتاريخ {0}{1}', [dateText(DateTime.fromMillisecondsSinceEpoch(a.confirmedAt!)), a.confirmedText == null ? '' : ': ${a.confirmedText}']),
            size: 9.5, color: PdfColors.grey700));
      }
      return out;
    },
  ));
  try {
    return await doc.save();
  } finally {
    trLangOverride = null;
  }
}

const _pGrey = PdfColor.fromInt(0xFFE6E6E6);

/// The statement as if printed on paper: black and white, its title framed at the head of every page,
/// a full grid whose head comes again on every page, the totals, then the balance in one line.
void _printed(pw.Document doc, Account a, List<String> curs, String period, List<(Entry, Uint8List)> shots, int? from, int? to) {
  final k = _st.prt;
  final size = k == 2 ? 8.6 : 10.0;
  final pad = k == 2 ? const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2.5) : const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5);
  pw.Widget c(String t, {bool bold = false, bool center = true, PdfColor? bg}) => pw.Container(
        color: bg,
        padding: pad,
        child: _t(t, size: size, bold: bold, align: center ? pw.TextAlign.center : null),
      );
  final shop = (Perks.I.printShop.isNotEmpty ? Perks.I.printShop : Ledger.I.ownerName).trim();
  final logo = Perks.I.printLogo;
  final title = _st.title.trim().isEmpty ? tr('كشف الحساب # {0}', [a.name]) : '${_st.title.trim()} # ${a.name}';
  pw.Widget head(pw.Context ctx) => pw.Column(children: [
        // «رسمي»: the shop's logo, name and line over a rule
        if (k == 3 && (logo != null || shop.isNotEmpty || Perks.I.printLine.isNotEmpty))
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.only(bottom: 6),
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.black, width: 1.4))),
            child: pw.Directionality(
              textDirection: _pdir,
              child: pw.Row(children: [
                if (logo != null) pw.Container(height: 44, width: 80, alignment: pw.Alignment.center, child: pw.Image(pw.MemoryImage(logo), fit: pw.BoxFit.contain)),
                if (logo != null) pw.SizedBox(width: 10),
                pw.Expanded(
                    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  if (shop.isNotEmpty) _t(shop, size: 13.5, bold: true),
                  if (Perks.I.printLine.isNotEmpty) _t(Perks.I.printLine, size: 8.5, color: PdfColors.grey800),
                ])),
              ]),
            ),
          ),
        pw.Container(
          width: double.infinity,
          margin: const pw.EdgeInsets.only(bottom: 6),
          padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 10),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.9)),
          child: _t(title, size: 13.5, bold: true, align: pw.TextAlign.center),
        ),
        if (ctx.pageNumber == 1) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 6), child: _t(period, size: 8.5, color: PdfColors.grey800, align: pw.TextAlign.center)),
      ]);
  pw.Widget foot(pw.Context ctx) => pw.Directionality(
        textDirection: pw.TextDirection.ltr,
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          _t('${ctx.pageNumber} / ${ctx.pagesCount}', size: 8.5, color: PdfColors.grey800, align: pw.TextAlign.left),
          _t(dateText(DateTime.now()), size: 8.5, color: PdfColors.grey800),
        ]),
      );
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.fromLTRB(26, 24, 26, k == 2 ? 18 : 22),
    textDirection: _pdir,
    header: head,
    footer: foot,
    build: (ctx) {
      final out = <pw.Widget>[];
      if (curs.isEmpty) out.add(_t(tr('لا توجد حركات في هذا الحساب.'), align: pw.TextAlign.center));
      for (final cur in curs) {
        final lines = statementLines(a.id, cur, from: from, to: to);
        if (lines.isEmpty) continue;
        double toMe = 0, iOwe = 0;
        final heads = <String>[
          if (k == 4) '#',
          _st.col('date'),
          _st.col('note'),
          if (k == 5) tr('المبلغ') else ...[_st.col('iOwe'), _st.col('toMe')],
          _st.col('run'),
        ];
        final rows = <List<pw.Widget>>[];
        var i = 0;
        for (final s in lines) {
          i++;
          if (s.e.dir > 0) {
            toMe += s.e.amount;
          } else {
            iOwe += s.e.amount;
          }
          rows.add([
            if (k == 4) c('$i'),
            c(dateText(DateTime.fromMillisecondsSinceEpoch(s.e.date))),
            c(s.e.note.isEmpty ? '-' : s.e.note, center: false),
            if (k == 5)
              c('${s.e.dir > 0 ? '+' : '−'}${money(s.e.amount)}')
            else ...[
              c(s.e.dir < 0 ? money(s.e.amount) : ''),
              c(s.e.dir > 0 ? money(s.e.amount) : ''),
            ],
            c(money(s.run, sign: true)),
          ]);
        }
        rows.add([
          if (k == 4) c('', bg: _pGrey),
          c('', bg: _pGrey),
          c(tr('إجمالي العمليات'), bold: true, center: false, bg: _pGrey),
          if (k == 5)
            c(money(toMe - iOwe, sign: true), bold: true, bg: _pGrey)
          else ...[
            c(money(iOwe), bold: true, bg: _pGrey),
            c(money(toMe), bold: true, bg: _pGrey),
          ],
          c('', bg: _pGrey),
        ]);
        final widths = <int, pw.TableColumnWidth>{};
        var n = 0;
        if (k == 4) widths[n++] = const pw.FixedColumnWidth(28);
        widths[n++] = pw.FixedColumnWidth(k == 2 ? 58 : 66);
        widths[n++] = const pw.FlexColumnWidth(3);
        if (k == 5) {
          widths[n++] = const pw.FixedColumnWidth(80);
        } else {
          widths[n++] = pw.FixedColumnWidth(k == 2 ? 62 : 70);
          widths[n++] = pw.FixedColumnWidth(k == 2 ? 62 : 70);
        }
        widths[n++] = pw.FixedColumnWidth(k == 2 ? 68 : 76);
        final w = _prtl ? <int, pw.TableColumnWidth>{for (final e in widths.entries) heads.length - 1 - e.key: e.value} : widths;
        if (curs.length > 1) out.add(pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4, top: 6), child: _t(tr('العملة: {0}', [curName(cur)]), bold: true, size: 11)));
        out.add(pw.Directionality(
          textDirection: pw.TextDirection.ltr,
          child: pw.Table(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.7),
            columnWidths: w,
            children: [
              pw.TableRow(repeat: true, decoration: const pw.BoxDecoration(color: _pGrey), children: [for (final h in (_prtl ? heads.reversed : heads)) c(h, bold: true)]),
              for (final r in rows) pw.TableRow(children: _prtl ? r.reversed.toList() : r),
            ],
          ),
        ));
        final bal = lines.last.run;
        final total = bal == 0
            ? tr('الإجمالي - الحساب خالص')
            : tr('الإجمالي - {0} {1} {2}', [bal > 0 ? tr('عنده لي') : tr('عندي له'), money(bal.abs()), curName(cur)]);
        out.add(k == 4
            ? pw.Container(
                margin: const pw.EdgeInsets.only(top: 8, bottom: 12),
                padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.4)),
                child: _t(total, bold: true, size: 12.5, align: pw.TextAlign.center),
              )
            : pw.Container(
                margin: const pw.EdgeInsets.only(top: 6, bottom: 12),
                padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.7)),
                child: _t(total, bold: true, size: k == 2 ? 10 : 11.5),
              ));
      }
      if (shots.isNotEmpty) {
        out.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 6, bottom: 6), child: _t(tr('صور الإيصالات'), bold: true, size: 11.5)));
        out.add(pw.Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in shots)
            pw.Container(
              width: 160,
              padding: const pw.EdgeInsets.all(4),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.5)),
              child: pw.Column(children: [
                pw.Container(height: 150, alignment: pw.Alignment.center, child: pw.Image(pw.MemoryImage(x.$2), fit: pw.BoxFit.contain)),
                pw.SizedBox(height: 3),
                _t('${dateText(DateTime.fromMillisecondsSinceEpoch(x.$1.date))}  •  ${money(x.$1.amount)} ${curName(x.$1.cur)}', size: 8.5, align: pw.TextAlign.center),
              ]),
            ),
        ]));
      }
      if (_st.footer.trim().isNotEmpty) out.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: _t(_st.footer.trim(), size: 9, align: pw.TextAlign.center)));
      if (shop.isNotEmpty && k != 3) out.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: _t(shop, size: 9, color: PdfColors.grey800, align: pw.TextAlign.center)));
      return out;
    },
  ));
}

/// A report of every account: balance per currency, with the totals at the end.
Future<Uint8List> summaryPdf({String? groupId, String? groupTitle}) async {
  trLangOverride = _pl;
  final title = groupTitle == null ? tr('تقرير إجمالي المبالغ') : tr('تقرير مجموعة {0}', [groupTitle]);
  await _fonts();
  await Perks.I.load();
  _st = Perks.I.current;
  final l = Ledger.I;
  trLangOverride = _pl;
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: _reg, bold: _bold));
  final accs = l.accountsIn(groupId);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 24),
    textDirection: _pdir,
    footer: _footer,
    build: (c) {
      final rows = <List<pw.Widget>>[];
      var i = 0;
      for (final a in accs) {
        for (final b in l.balances(a.id).entries) {
          if (b.value == 0 && l.hideZero) continue;
          i++;
          rows.add([
            _cell('$i', center: true),
            _cell(a.name),
            _cell(l.group(a.groupId)?.name ?? ''),
            _cell(b.value > 0 ? money(b.value) : '', center: true, color: _green),
            _cell(b.value < 0 ? money(-b.value) : '', center: true, color: _red),
            _cell(curName(b.key), center: true),
          ]);
        }
      }
      final out = <pw.Widget>[
        _title(title, '${groupId == null ? tr('كل المجموعات') : (l.group(groupId)?.name ?? '')}  •  ${dateText(DateTime.now())}'),
        _table([tr('م'), tr('الحساب'), tr('المجموعة'), tr('عنده لي'), tr('عندي له'), tr('العملة')], rows,
            {0: const pw.FixedColumnWidth(26), 1: const pw.FlexColumnWidth(3), 2: const pw.FlexColumnWidth(1.4), 3: const pw.FixedColumnWidth(70), 4: const pw.FixedColumnWidth(70), 5: const pw.FixedColumnWidth(62)}),
        pw.SizedBox(height: 14),
      ];
      for (final t in l.totals(groupId: groupId).entries) {
        out.add(pw.Container(
          margin: pw.EdgeInsets.only(bottom: 6),
          padding: pw.EdgeInsets.symmetric(vertical: 7, horizontal: 12),
          decoration: pw.BoxDecoration(color: _head, borderRadius: pw.BorderRadius.circular(6)),
          child: _t(tr('{0}:  عنده لي {1}   •   عندي له {2}   •   الصافي {3}', [t.key, money(t.value.toMe), money(t.value.iOwe), money(t.value.net, sign: true)]),
              bold: true, size: 11, align: pw.TextAlign.center),
        ));
      }
      return out;
    },
  ));
  try {
    return await doc.save();
  } finally {
    trLangOverride = null;
  }
}

/// Every line of the book (or of one group) in one table, newest first.
Future<Uint8List> allLinesPdf({String? groupId}) async {
  await _fonts();
  await Perks.I.load();
  _st = Perks.I.current;
  final l = Ledger.I;
  trLangOverride = _pl;
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: _reg, bold: _bold));
  final es = l.entries.where((e) => groupId == null || l.account(e.acc)?.groupId == groupId).toList()..sort((a, b) => b.date.compareTo(a.date));
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.fromLTRB(28, 28, 28, 24),
    textDirection: _pdir,
    footer: _footer,
    build: (c) => [
      _title(tr('تقرير تفاصيل كل المبالغ'), dateText(DateTime.now())),
      _table(
        [tr('التاريخ'), tr('الحساب'), tr('التفاصيل'), tr('عنده لي'), tr('عندي له'), tr('العملة')],
        [
          for (final e in es)
            [
              _cell(dateText(DateTime.fromMillisecondsSinceEpoch(e.date)), center: true),
              _cell(l.account(e.acc)?.name ?? ''),
              _cell(e.note.isEmpty ? '-' : e.note),
              _cell(e.dir > 0 ? money(e.amount) : '', center: true, color: _green),
              _cell(e.dir < 0 ? money(e.amount) : '', center: true, color: _red),
              _cell(curName(e.cur), center: true),
            ]
        ],
        {0: const pw.FixedColumnWidth(66), 1: const pw.FlexColumnWidth(1.6), 2: const pw.FlexColumnWidth(2.4), 3: const pw.FixedColumnWidth(60), 4: const pw.FixedColumnWidth(60), 5: const pw.FixedColumnWidth(56)},
      ),
    ],
  ));
  try {
    return await doc.save();
  } finally {
    trLangOverride = null;
  }
}

Future<void> sharePdf(Uint8List bytes, String name) async {
  Plus.I.used('pdf');
  final n = '${_safeName(name)}.pdf';
  await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'application/pdf', name: n)], fileNameOverrides: [n], subject: name, sharePositionOrigin: shareOrigin());
}

/// The statement as a sheet that opens in Excel (a CSV with the mark that tells Excel it is Arabic text).
Future<void> shareStatementCsv(Account a) async {
  Plus.I.used('excel');
  final l = Ledger.I;
  final b = StringBuffer();
  String q(String s) => '"${s.replaceAll('"', '""')}"';
  b.writeln([q(tr('التاريخ')), q(tr('الوقت')), q(tr('التفاصيل')), q(tr('عنده لي')), q(tr('عندي له')), q(tr('العملة')), q(tr('الرصيد'))].join(','));
  for (final cur in l.entriesOf(a.id).map((e) => e.cur).toSet()) {
    for (final s in statementLines(a.id, cur)) {
      final d = DateTime.fromMillisecondsSinceEpoch(s.e.date);
      b.writeln([
        q(dateText(d)),
        q(timeText(d)),
        q(s.e.note),
        s.e.dir > 0 ? s.e.amount.toString() : '',
        s.e.dir < 0 ? s.e.amount.toString() : '',
        q(cur),
        s.run.toStringAsFixed(2),
      ].join(','));
    }
  }
  final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(b.toString())]);
  final n = '${_safeName(tr('كشف {0}', [a.name]))}.csv';
  await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'text/csv', name: n)], fileNameOverrides: [n], subject: a.name, sharePositionOrigin: shareOrigin());
}

/// The statement as words, to send in a message.
String statementText(Account a, {int last = 15}) {
  final l = Ledger.I;
  final b = StringBuffer(tr('كشف حساب: {0}\n', [a.name]));
  for (final cur in l.entriesOf(a.id).map((e) => e.cur).toSet()) {
    final lines = statementLines(a.id, cur);
    if (lines.isEmpty) continue;
    b.writeln('');
    if (lines.length > last) b.writeln(tr('(آخر {0} حركة من {1})', [last, lines.length]));
    for (final s in lines.skip(lines.length > last ? lines.length - last : 0)) {
      final d = DateTime.fromMillisecondsSinceEpoch(s.e.date);
      b.writeln('${dateText(d)}  ${s.e.dir > 0 ? tr('عنده لي') : tr('عندي له')} ${money(s.e.amount)} ${curName(cur)}${s.e.note.isEmpty ? '' : ' - ${s.e.note}'}');
    }
    final bal = lines.last.run;
    b.writeln(bal == 0 ? tr('الرصيد ({0}): الحساب خالص', [cur]) : tr('الرصيد ({0}): {1} {2}', [cur, bal > 0 ? tr('عنده لي') : tr('عندي له'), money(bal.abs())]));
  }
  final owner = l.ownerName.trim();
  b.write(tr('\n{0}دفتر الحسابات الذكي', [owner.isEmpty ? '' : '$owner - ']));
  return b.toString();
}

/// A gentle reminder of what someone owes him, ready to send on WhatsApp, with the statement under it.
/// Null when nothing is owed to him.
String? debtReminderText(Account a) {
  final l = Ledger.I;
  final owed = l.balances(a.id).entries.where((e) => e.value > 0).toList();
  if (owed.isEmpty) return null;
  final now = DateTime.now().millisecondsSinceEpoch;
  final due = (l.reminders.where((r) => r.acc == a.id && !r.done).toList()..sort((x, y) => x.date.compareTo(y.date)));
  final b = StringBuffer(tr('السلام عليكم ورحمة الله وبركاته\n'));
  b.writeln(tr('أخي {0}، أرجو أن تكون بخير وعافية.', [a.name]));
  b.writeln('');
  b.writeln(tr('هذا تذكير لطيف بالحساب الذي بيننا، والباقي عندك:'));
  for (final e in owed) {
    b.writeln('• ${money(e.value)} ${e.key}');
  }
  if (due.isNotEmpty) {
    final d = DateTime.fromMillisecondsSinceEpoch(due.first.date);
    b.writeln(due.first.date < now ? tr('وكان موعد السداد المتفق عليه {0}.', [dateText(d)]) : tr('وموعد السداد المتفق عليه {0}.', [dateText(d)]));
  }
  b.writeln('');
  b.writeln(tr('وإن كان عندك أي ملاحظة على الحساب فأخبرني، وجزاك الله خيرًا.'));
  b.writeln('');
  b.write('— — —\n');
  b.write(statementText(a, last: 8));
  return b.toString();
}

Future<void> shareText(String text, {String? subject}) => Share.share(text, subject: subject, sharePositionOrigin: shareOrigin());

/// Where the share sheet comes from. The newer iPhones and the iPad refuse to open it without
/// a place on the screen, so it is the middle of the screen.
Rect shareOrigin() {
  try {
    final v = WidgetsBinding.instance.platformDispatcher.views.first;
    final sz = v.physicalSize / v.devicePixelRatio;
    return Rect.fromLTWH(sz.width / 2 - 1, sz.height / 2 - 1, 2, 2);
  } catch (_) {
    return const Rect.fromLTWH(100, 100, 2, 2);
  }
}

/// Opens WhatsApp with the words ready; to the person's number when it is known.
Future<bool> sendWhatsApp(String text, {String phone = ''}) async {
  Plus.I.used('wa');
  final p = westDigits(phone).replaceAll(RegExp(r'[^0-9]'), '');
  final u = Uri.parse('https://wa.me/${p.isEmpty ? '' : p}?text=${Uri.encodeComponent(text)}');
  return launchUrl(u, mode: LaunchMode.externalApplication);
}

Future<bool> callPhone(String phone) {
  final p = westDigits(phone).replaceAll(RegExp(r'[^0-9+]'), '');
  return launchUrl(Uri.parse('tel:$p'));
}

Future<bool> sendSms(String text, {String phone = ''}) async {
  Plus.I.used('sms');
  final p = westDigits(phone).replaceAll(RegExp(r'[^0-9+]'), '');
  final u = Uri.parse('sms:$p?body=${Uri.encodeComponent(text)}');
  return launchUrl(u, mode: LaunchMode.externalApplication);
}

/// The whole book as one file he keeps where he likes (Files, Google Drive, WhatsApp to himself…).
Future<void> shareBackup() async {
  final l = Ledger.I;
  final j = l.toJson();
  j['photos'] = await Photos.all();
  final bytes = Uint8List.fromList(utf8.encode(jsonEncode(j)));
  final d = DateTime.now();
  final n = tr('نسخة دفتر الحسابات {0}-{1}-{2}.json', [d.year, two(d.month), two(d.day)]);
  await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'application/json', name: n)], fileNameOverrides: [n], subject: tr('نسخة دفتر الحسابات الذكي'), sharePositionOrigin: shareOrigin());
  l.lastBackup = d.millisecondsSinceEpoch;
  l.savePrefs();
}

Future<SharedPreferences> _sp() => SharedPreferences.getInstance();

/// The pictures of receipts, kept apart from the book so the book stays light.
class Photos {
  static const _p = 'ph_';
  static Future<Map<String, String>> all() async {
    final sp = await _sp();
    return {for (final k in sp.getKeys().where((k) => k.startsWith(_p))) k.substring(_p.length): sp.getString(k) ?? ''};
  }

  static Future<void> put(String id, Uint8List bytes) async {
    Plus.I.used('photo');
    await (await _sp()).setString('$_p$id', base64Encode(bytes));
  }
  static Future<Uint8List?> get(String id) async {
    final s = (await _sp()).getString('$_p$id');
    return s == null ? null : base64Decode(s);
  }

  static Future<void> remove(String id) async => (await _sp()).remove('$_p$id');
  static Future<void> restore(Map<String, dynamic> m) async {
    final sp = await _sp();
    for (final e in m.entries) {
      if (e.value is String) await sp.setString('$_p${e.key}', e.value as String);
    }
  }
}
