import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'export.dart';
import 'perks.dart';
import 'plus.dart';

/// «الإرسال التلقائي» (a member's thing): a message to the person on each new line, and a gentle
/// reminder when he is late. It goes from the trader's own phone, so it costs nothing:
/// a text message through one iPhone shortcut he adds once (sent with no tap), or WhatsApp opened
/// with the words ready (WhatsApp lets no app press «send» for him).
class Sender extends ChangeNotifier {
  Sender._();
  static final Sender I = Sender._();

  /// The name the shortcut must carry, exactly.
  static String get shortcutName => tr('دفتر الحسابات');

  /// The shortcut can only be on the iPhone.
  static bool get iPhone => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  bool shortcutReady = false; // he tried it and the message reached him
  bool onOpen = true; // send the due reminders when the book is opened
  String lineText = '', remindText = '';
  int _lastRun = 0;
  bool _loaded = false;

  static String get defaultLine => tr('السلام عليكم {الاسم}\nقيد جديد: {القيد}\nالرصيد الآن: {الرصيد}\n{المحل}');
  static String get defaultRemind => tr('السلام عليكم {الاسم}، أرجو أن تكون بخير.\nتذكير لطيف بالحساب الذي بيننا: الباقي عندك {الرصيد}.\nوجزاك الله خيرًا.\n{المحل}');

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    shortcutReady = p.getBool('sd_ready') ?? false;
    onOpen = p.getBool('sd_open') ?? true;
    lineText = p.getString('sd_line') ?? '';
    remindText = p.getString('sd_remind') ?? '';
    _lastRun = p.getInt('sd_run') ?? 0;
    notifyListeners();
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('sd_ready', shortcutReady);
    await p.setBool('sd_open', onOpen);
    await p.setString('sd_line', lineText);
    await p.setString('sd_remind', remindText);
    notifyListeners();
  }

  String _balance(Account a) {
    final l = Ledger.I;
    final parts = <String>[];
    for (final b in l.balances(a.id).entries) {
      if (b.value == 0) continue;
      parts.add('${b.value > 0 ? tr('عنده لي') : tr('عندي له')} ${money(b.value.abs())} ${curName(b.key)}');
    }
    return parts.isEmpty ? tr('الحساب خالص') : parts.join(tr('، '));
  }

  String _shop() {
    final s = Perks.I.shopName.trim().isNotEmpty ? Perks.I.shopName.trim() : Ledger.I.ownerName.trim();
    return s.isEmpty ? tr('دفتر الحسابات الذكي') : s;
  }

  /// The words that go to him: the trader's own template, with the person's name, the line and the balance.
  String words(Account a, {Entry? line, bool remind = false}) {
    var t = remind ? (remindText.trim().isEmpty ? defaultRemind : remindText) : (lineText.trim().isEmpty ? defaultLine : lineText);
    final ln = line == null ? '' : '${line.dir > 0 ? tr('عليك') : tr('لك')} ${money(line.amount)} ${curName(line.cur)}${line.note.isEmpty ? '' : ' (${line.note})'}';
    t = t
        .replaceAll(tr('{الاسم}'), a.name)
        .replaceAll(tr('{القيد}'), ln)
        .replaceAll(tr('{الرصيد}'), _balance(a))
        .replaceAll(tr('{المحل}'), _shop());
    return t.trim();
  }

  /// Sends [items] (phone, words) as text messages through the shortcut, all in one go.
  Future<bool> viaShortcut(List<(String, String)> items) {
    final payload = jsonEncode({
      'm': [for (final i in items) {'p': westDigits(i.$1).replaceAll(RegExp(r'[^0-9+]'), ''), 't': i.$2}]
    });
    final u = Uri.parse('shortcuts://x-callback-url/run-shortcut?name=${Uri.encodeComponent(shortcutName)}'
        '&input=text&text=${Uri.encodeComponent(payload)}&x-success=${Uri.encodeComponent('smartledger://')}');
    return launchUrl(u, mode: LaunchMode.externalApplication);
  }

  /// One message to one person, the way chosen for him.
  Future<bool> sendTo(Account a, String text) async {
    Plus.I.used('auto');
    if (a.phone.trim().isEmpty) return false;
    bool ok;
    if (a.via == 'sms') {
      ok = iPhone && shortcutReady ? await viaShortcut([(a.phone, text)]) : await sendSms(text, phone: a.phone);
    } else {
      ok = await sendWhatsApp(text, phone: a.phone);
    }
    if (ok) {
      a.lastSent = DateTime.now().millisecondsSinceEpoch;
      Ledger.I.touch();
    }
    return ok;
  }

  /// After a new line by his hand: sent to the person when he asked for it.
  Future<void> afterLine(Entry e) async {
    if (!Plus.I.member) return;
    await load();
    final a = Ledger.I.account(e.acc);
    if (a == null || !a.autoEach || a.phone.trim().isEmpty) return;
    await Future.delayed(const Duration(milliseconds: 700));
    await sendTo(a, words(a, line: e));
  }

  /// Those who are late: a reminder asked for, something owed to him, and the days passed since the
  /// last line and the last message.
  List<Account> due() {
    final l = Ledger.I;
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      for (final a in l.accounts)
        if (!a.archived && a.autoEvery > 0 && a.phone.trim().isNotEmpty && l.mainBalance(a).$2 > 0)
          if (now - l.lastMove(a.id) >= a.autoEvery * 86400000 && now - a.lastSent >= a.autoEvery * 86400000) a
    ];
  }

  /// When the book opens (once in a day): the due reminders by text message go through the shortcut
  /// by themselves; the WhatsApp ones wait in «التنبيهات» for his tap.
  Future<void> onBookOpened() async {
    if (!Plus.I.member) return;
    await load();
    if (!onOpen || !iPhone || !shortcutReady) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastRun < 20 * 3600000) return;
    final sms = due().where((a) => a.via == 'sms').toList();
    if (sms.isEmpty) return;
    _lastRun = now;
    (await SharedPreferences.getInstance()).setInt('sd_run', now);
    final ok = await viaShortcut([for (final a in sms) (a.phone, words(a, remind: true))]);
    if (ok) {
      for (final a in sms) {
        a.lastSent = now;
      }
      Ledger.I.touch();
    }
  }
}
