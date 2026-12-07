import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/ledger.dart';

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

const _gold = PdfColor.fromInt(0xFF9C7A2C);
const _green = PdfColor.fromInt(0xFF2E8B63);
const _red = PdfColor.fromInt(0xFFC23B3B);
const _head = PdfColor.fromInt(0xFFF3ECDC);
const _line = PdfColor.fromInt(0xFFD9D2C3);

pw.Widget _t(String s, {double size = 10.5, bool bold = false, PdfColor? color, pw.TextAlign align = pw.TextAlign.right}) => pw.Text(s,
    textDirection: pw.TextDirection.rtl,
    textAlign: align,
    style: pw.TextStyle(font: bold ? _bold : _reg, fontSize: size, color: color ?? PdfColors.black));

pw.Widget _cell(String s, {bool bold = false, PdfColor? color, bool center = false, PdfColor? bg}) => pw.Container(
      color: bg,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: _t(s, bold: bold, color: color, align: center ? pw.TextAlign.center : pw.TextAlign.right),
    );

/// A table whose columns are given right to left, as they are read; it is laid out left to right.
pw.Widget _table(List<String> heads, List<List<pw.Widget>> rows, Map<int, pw.TableColumnWidth> widths) {
  final n = heads.length;
  final w = <int, pw.TableColumnWidth>{for (final e in widths.entries) n - 1 - e.key: e.value};
  return pw.Directionality(
    textDirection: pw.TextDirection.ltr,
    child: pw.Table(
      border: pw.TableBorder.all(color: _line, width: 0.6),
      columnWidths: w,
      children: [
        pw.TableRow(children: [for (final h in heads.reversed) _cell(h, bold: true, center: true, bg: _head)]),
        for (final r in rows) pw.TableRow(children: r.reversed.toList()),
      ],
    ),
  );
}

pw.Widget _footer(pw.Context c) {
  final now = DateTime.now();
  final owner = Ledger.I.ownerName.trim();
  return pw.Container(
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6))),
    child: pw.Directionality(
      textDirection: pw.TextDirection.ltr,
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        _t('${c.pageNumber} / ${c.pagesCount}   ${dateText(now)}', size: 8.5, color: PdfColors.grey700, align: pw.TextAlign.left),
        _t(owner.isEmpty ? 'دفتر الحسابات الذكي' : '$owner  •  دفتر الحسابات الذكي', size: 8.5, color: PdfColors.grey700),
      ]),
    ),
  );
}

pw.Widget _title(String title, String sub) => pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _gold, width: 1), borderRadius: pw.BorderRadius.circular(8)),
      child: pw.Column(children: [
        _t(title, size: 16, bold: true, color: _gold, align: pw.TextAlign.center),
        if (sub.isNotEmpty) pw.SizedBox(height: 3),
        if (sub.isNotEmpty) _t(sub, size: 9.5, color: PdfColors.grey700, align: pw.TextAlign.center),
      ]),
    );

/// The statement of one account as a PDF: a table for each currency, its totals and the balance in words.
Future<Uint8List> statementPdf(Account a, {int? from, int? to}) async {
  await _fonts();
  final l = Ledger.I;
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: _reg, bold: _bold));
  final curs = l.entriesOf(a.id).map((e) => e.cur).toSet().toList();
  final period = (from == null && to == null)
      ? 'كل الحركات'
      : 'من ${from == null ? 'البداية' : dateText(DateTime.fromMillisecondsSinceEpoch(from))} إلى ${dateText(DateTime.fromMillisecondsSinceEpoch(to ?? DateTime.now().millisecondsSinceEpoch))}';
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 24),
    textDirection: pw.TextDirection.rtl,
    footer: _footer,
    build: (c) {
      final out = <pw.Widget>[_title('كشف حساب: ${a.name}', period)];
      if (curs.isEmpty) out.add(_t('لا توجد حركات في هذا الحساب.', align: pw.TextAlign.center));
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
          _cell('إجمالي العمليات', bold: true),
          _cell(money(toMe), center: true, bold: true, color: _green),
          _cell(money(iOwe), center: true, bold: true, color: _red),
          _cell(''),
        ]);
        final bal = lines.last.run;
        if (curs.length > 1) out.add(pw.Padding(padding: const pw.EdgeInsets.only(bottom: 6, top: 6), child: _t('العملة: $cur', bold: true, size: 12)));
        out.add(_table(
          ['التاريخ', 'التفاصيل', 'عنده لي', 'عندي له', 'الرصيد'],
          rows,
          {0: const pw.FixedColumnWidth(70), 1: const pw.FlexColumnWidth(3), 2: const pw.FixedColumnWidth(66), 3: const pw.FixedColumnWidth(66), 4: const pw.FixedColumnWidth(70)},
        ));
        out.add(pw.Container(
          margin: const pw.EdgeInsets.only(top: 8, bottom: 14),
          padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: pw.BoxDecoration(color: bal >= 0 ? const PdfColor.fromInt(0xFFE8F4EE) : const PdfColor.fromInt(0xFFF8E6E6), borderRadius: pw.BorderRadius.circular(6)),
          child: _t(
              bal == 0 ? 'الرصيد: الحساب خالص' : 'الرصيد: ${bal > 0 ? 'عنده لي' : 'عندي له'} ${money(bal.abs())} $cur',
              bold: true,
              size: 12,
              color: bal >= 0 ? _green : _red,
              align: pw.TextAlign.center),
        ));
      }
      if (a.confirmedAt != null) {
        out.add(_t('صادق الطرف الآخر على الرصيد بتاريخ ${dateText(DateTime.fromMillisecondsSinceEpoch(a.confirmedAt!))}${a.confirmedText == null ? '' : ': ${a.confirmedText}'}',
            size: 9.5, color: PdfColors.grey700));
      }
      return out;
    },
  ));
  return doc.save();
}

/// A report of every account: balance per currency, with the totals at the end.
Future<Uint8List> summaryPdf({String? groupId, String title = 'تقرير إجمالي المبالغ'}) async {
  await _fonts();
  final l = Ledger.I;
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: _reg, bold: _bold));
  final accs = l.accountsIn(groupId);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 24),
    textDirection: pw.TextDirection.rtl,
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
            _cell(b.key, center: true),
          ]);
        }
      }
      final out = <pw.Widget>[
        _title(title, '${groupId == null ? 'كل المجموعات' : (l.group(groupId)?.name ?? '')}  •  ${dateText(DateTime.now())}'),
        _table(['م', 'الحساب', 'المجموعة', 'عنده لي', 'عندي له', 'العملة'], rows,
            {0: const pw.FixedColumnWidth(26), 1: const pw.FlexColumnWidth(3), 2: const pw.FlexColumnWidth(1.4), 3: const pw.FixedColumnWidth(70), 4: const pw.FixedColumnWidth(70), 5: const pw.FixedColumnWidth(62)}),
        pw.SizedBox(height: 14),
      ];
      for (final t in l.totals(groupId: groupId).entries) {
        out.add(pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 6),
          padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 12),
          decoration: pw.BoxDecoration(color: _head, borderRadius: pw.BorderRadius.circular(6)),
          child: _t('${t.key}:  عنده لي ${money(t.value.toMe)}   •   عندي له ${money(t.value.iOwe)}   •   الصافي ${money(t.value.net, sign: true)}',
              bold: true, size: 11, align: pw.TextAlign.center),
        ));
      }
      return out;
    },
  ));
  return doc.save();
}

/// Every line of the book (or of one group) in one table, newest first.
Future<Uint8List> allLinesPdf({String? groupId}) async {
  await _fonts();
  final l = Ledger.I;
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: _reg, bold: _bold));
  final es = l.entries.where((e) => groupId == null || l.account(e.acc)?.groupId == groupId).toList()..sort((a, b) => b.date.compareTo(a.date));
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 24),
    textDirection: pw.TextDirection.rtl,
    footer: _footer,
    build: (c) => [
      _title('تقرير تفاصيل كل المبالغ', dateText(DateTime.now())),
      _table(
        ['التاريخ', 'الحساب', 'التفاصيل', 'عنده لي', 'عندي له', 'العملة'],
        [
          for (final e in es)
            [
              _cell(dateText(DateTime.fromMillisecondsSinceEpoch(e.date)), center: true),
              _cell(l.account(e.acc)?.name ?? ''),
              _cell(e.note.isEmpty ? '-' : e.note),
              _cell(e.dir > 0 ? money(e.amount) : '', center: true, color: _green),
              _cell(e.dir < 0 ? money(e.amount) : '', center: true, color: _red),
              _cell(e.cur, center: true),
            ]
        ],
        {0: const pw.FixedColumnWidth(66), 1: const pw.FlexColumnWidth(1.6), 2: const pw.FlexColumnWidth(2.4), 3: const pw.FixedColumnWidth(60), 4: const pw.FixedColumnWidth(60), 5: const pw.FixedColumnWidth(56)},
      ),
    ],
  ));
  return doc.save();
}

Future<void> sharePdf(Uint8List bytes, String name) async {
  final n = '${_safeName(name)}.pdf';
  await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'application/pdf', name: n)], fileNameOverrides: [n], subject: name);
}

/// The statement as a sheet that opens in Excel (a CSV with the mark that tells Excel it is Arabic text).
Future<void> shareStatementCsv(Account a) async {
  final l = Ledger.I;
  final b = StringBuffer();
  String q(String s) => '"${s.replaceAll('"', '""')}"';
  b.writeln([q('التاريخ'), q('الوقت'), q('التفاصيل'), q('عنده لي'), q('عندي له'), q('العملة'), q('الرصيد')].join(','));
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
  final n = '${_safeName('كشف ${a.name}')}.csv';
  await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'text/csv', name: n)], fileNameOverrides: [n], subject: a.name);
}

/// The statement as words, to send in a message.
String statementText(Account a, {int last = 15}) {
  final l = Ledger.I;
  final b = StringBuffer('كشف حساب: ${a.name}\n');
  for (final cur in l.entriesOf(a.id).map((e) => e.cur).toSet()) {
    final lines = statementLines(a.id, cur);
    if (lines.isEmpty) continue;
    b.writeln('');
    if (lines.length > last) b.writeln('(آخر $last حركة من ${lines.length})');
    for (final s in lines.skip(lines.length > last ? lines.length - last : 0)) {
      final d = DateTime.fromMillisecondsSinceEpoch(s.e.date);
      b.writeln('${dateText(d)}  ${s.e.dir > 0 ? 'عنده لي' : 'عندي له'} ${money(s.e.amount)} $cur${s.e.note.isEmpty ? '' : ' - ${s.e.note}'}');
    }
    final bal = lines.last.run;
    b.writeln(bal == 0 ? 'الرصيد ($cur): الحساب خالص' : 'الرصيد ($cur): ${bal > 0 ? 'عنده لي' : 'عندي له'} ${money(bal.abs())}');
  }
  final owner = l.ownerName.trim();
  b.write('\n${owner.isEmpty ? '' : '$owner - '}دفتر الحسابات الذكي');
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
  final b = StringBuffer('السلام عليكم ورحمة الله وبركاته\n');
  b.writeln('أخي ${a.name}، أرجو أن تكون بخير وعافية.');
  b.writeln('');
  b.writeln('هذا تذكير لطيف بالحساب الذي بيننا، والباقي عندك:');
  for (final e in owed) {
    b.writeln('• ${money(e.value)} ${e.key}');
  }
  if (due.isNotEmpty) {
    final d = DateTime.fromMillisecondsSinceEpoch(due.first.date);
    b.writeln(due.first.date < now ? 'وكان موعد السداد المتفق عليه ${dateText(d)}.' : 'وموعد السداد المتفق عليه ${dateText(d)}.');
  }
  b.writeln('');
  b.writeln('وإن كان عندك أي ملاحظة على الحساب فأخبرني، وجزاك الله خيرًا.');
  b.writeln('');
  b.write('— — —\n');
  b.write(statementText(a, last: 8));
  return b.toString();
}

Future<void> shareText(String text, {String? subject}) => Share.share(text, subject: subject);

/// Opens WhatsApp with the words ready; to the person's number when it is known.
Future<bool> sendWhatsApp(String text, {String phone = ''}) async {
  final p = westDigits(phone).replaceAll(RegExp(r'[^0-9]'), '');
  final u = Uri.parse('https://wa.me/${p.isEmpty ? '' : p}?text=${Uri.encodeComponent(text)}');
  return launchUrl(u, mode: LaunchMode.externalApplication);
}

Future<bool> callPhone(String phone) {
  final p = westDigits(phone).replaceAll(RegExp(r'[^0-9+]'), '');
  return launchUrl(Uri.parse('tel:$p'));
}

Future<bool> sendSms(String text, {String phone = ''}) async {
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
  final n = 'نسخة دفتر الحسابات ${d.year}-${two(d.month)}-${two(d.day)}.json';
  await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'application/json', name: n)], fileNameOverrides: [n], subject: 'نسخة دفتر الحسابات الذكي');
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

  static Future<void> put(String id, Uint8List bytes) async => (await _sp()).setString('$_p$id', base64Encode(bytes));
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
