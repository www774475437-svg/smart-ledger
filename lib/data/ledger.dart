import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import '../l10n/tr.dart';
import 'pay_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// He is owed (عنده لي) is +1; he owes (عندي له) is -1.
const int kOwedToMe = 1, kIOwe = -1;

int _seq = 0;
String newId() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_seq++ % 1296).toRadixString(36)}';

class Group {
  final String id;
  String name;
  Group(this.id, this.name);
  Map<String, dynamic> toJson() => {'id': id, 'n': name};
  factory Group.fromJson(Map<String, dynamic> j) => Group(j['id'] as String, (j['n'] ?? '') as String);
}

class Account {
  final String id;
  String name;
  String groupId;
  String phone;
  String note;

  /// The most he may owe (in the account's own currency); null when there is no ceiling.
  double? limit;

  /// The currency new entries in this account start with.
  String cur;
  int created;
  bool pinned;

  /// A closed account stays with its history but leaves the main list.
  bool archived;

  /// When the other side last agreed the balance (مصادقة), and the balance agreed then.
  int? confirmedAt;
  String? confirmedText;

  /// Sending to him by itself (a member's thing): by WhatsApp ('wa') or a text message ('sms');
  /// [autoEach] on every new line, [autoEvery] a reminder when he is late so many days (0: none),
  /// and when the last was sent.
  String via;
  bool autoEach;
  int autoEvery;
  int lastSent;

  /// His bell is off: nothing of his is announced (his answers are still kept and listed).
  bool mute;

  Account({
    required this.id,
    required this.name,
    required this.groupId,
    this.phone = '',
    this.note = '',
    this.limit,
    required this.cur,
    required this.created,
    this.pinned = false,
    this.archived = false,
    this.confirmedAt,
    this.confirmedText,
    this.via = 'wa',
    this.autoEach = false,
    this.autoEvery = 0,
    this.lastSent = 0,
    this.mute = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'n': name,
        'g': groupId,
        if (phone.isNotEmpty) 'ph': phone,
        if (note.isNotEmpty) 'no': note,
        if (limit != null) 'lim': limit,
        'c': cur,
        't': created,
        if (pinned) 'pin': 1,
        if (archived) 'ar': 1,
        if (confirmedAt != null) 'cf': confirmedAt,
        if (confirmedText != null) 'cft': confirmedText,
        if (via != 'wa') 'via': via,
        if (autoEach) 'ae': 1,
        if (autoEvery > 0) 'av': autoEvery,
        if (lastSent > 0) 'ls': lastSent,
        if (mute) 'mu': 1,
      };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        id: j['id'] as String,
        name: (j['n'] ?? '') as String,
        groupId: (j['g'] ?? 'g0') as String,
        phone: (j['ph'] ?? '') as String,
        note: (j['no'] ?? '') as String,
        limit: (j['lim'] as num?)?.toDouble(),
        cur: (j['c'] ?? 'دولار') as String,
        created: (j['t'] as num?)?.toInt() ?? 0,
        pinned: j['pin'] == 1,
        archived: j['ar'] == 1,
        confirmedAt: (j['cf'] as num?)?.toInt(),
        confirmedText: j['cft'] as String?,
        via: (j['via'] ?? 'wa') as String,
        autoEach: j['ae'] == 1,
        autoEvery: (j['av'] as num?)?.toInt() ?? 0,
        lastSent: (j['ls'] as num?)?.toInt() ?? 0,
        mute: j['mu'] == 1,
      );
}

/// «الصندوق»: one line of money in or out (a shop's or a house's), apart from the accounts.
class CashLine {
  final String id;
  int date;
  double amount;

  /// true: money in (دخل); false: money out (مصروف).
  bool income;
  String cur, cat, note;

  /// Which of his boxes (cash, a bank, a wallet) it went in or out of: '' is the first, «نقد».
  String box;

  /// Who it was paid to or came from: a shop, a company, a person.
  String who;

  /// A move between two of his own boxes: the same mark on both halves, kept out of in and out.
  String xfer;

  /// Written by itself from a repeating line (إيجار كل شهر): that line's mark.
  String rec;
  CashLine(
      {required this.id,
      required this.date,
      required this.amount,
      required this.income,
      required this.cur,
      this.cat = '',
      this.note = '',
      this.box = '',
      this.who = '',
      this.xfer = '',
      this.rec = ''});
  Map<String, dynamic> toJson() => {
        'i': id,
        'd': date,
        'a': amount,
        'k': income ? 1 : 0,
        'c': cur,
        if (cat.isNotEmpty) 'g': cat,
        if (note.isNotEmpty) 'n': note,
        if (box.isNotEmpty) 'b': box,
        if (who.isNotEmpty) 'w': who,
        if (xfer.isNotEmpty) 'x': xfer,
        if (rec.isNotEmpty) 'r': rec,
      };
  factory CashLine.fromJson(Map<String, dynamic> j) => CashLine(
      id: '${j['i']}',
      date: (j['d'] as num?)?.toInt() ?? 0,
      amount: (j['a'] as num?)?.toDouble() ?? 0,
      income: j['k'] == 1,
      cur: '${j['c'] ?? 'دولار'}',
      cat: '${j['g'] ?? ''}',
      note: '${j['n'] ?? ''}',
      box: '${j['b'] ?? ''}',
      who: '${j['w'] ?? ''}',
      xfer: '${j['x'] ?? ''}',
      rec: '${j['r'] ?? ''}');
}

/// A line of the box that comes back every month by itself (rent, a subscription, a salary).
class Repeat {
  final String id;
  double amount;
  bool income;
  String cur, cat, note, box, who;

  /// The day of the month it falls on (1 to 28), and the last month written (year*100+month).
  int day;
  int last;
  Repeat(
      {required this.id,
      required this.amount,
      required this.income,
      required this.cur,
      this.cat = '',
      this.note = '',
      this.box = '',
      this.who = '',
      this.day = 1,
      this.last = 0});
  Map<String, dynamic> toJson() => {
        'i': id,
        'a': amount,
        'k': income ? 1 : 0,
        'c': cur,
        if (cat.isNotEmpty) 'g': cat,
        if (note.isNotEmpty) 'n': note,
        if (box.isNotEmpty) 'b': box,
        if (who.isNotEmpty) 'w': who,
        'dy': day,
        'ls': last,
      };
  factory Repeat.fromJson(Map<String, dynamic> j) => Repeat(
      id: '${j['i']}',
      amount: (j['a'] as num?)?.toDouble() ?? 0,
      income: j['k'] == 1,
      cur: '${j['c'] ?? 'دولار'}',
      cat: '${j['g'] ?? ''}',
      note: '${j['n'] ?? ''}',
      box: '${j['b'] ?? ''}',
      who: '${j['w'] ?? ''}',
      day: (j['dy'] as num?)?.toInt() ?? 1,
      last: (j['ls'] as num?)?.toInt() ?? 0);
}

/// One of his boxes of money: cash in hand, a bank account or a wallet.
class CashBox {
  final String id;
  String name;

  /// 'cash', 'bank' or 'wallet'.
  String kind;
  int color;
  CashBox({required this.id, required this.name, this.kind = 'cash', this.color = 0xFF2E8B63});
  Map<String, dynamic> toJson() => {'i': id, 'n': name, 'k': kind, 'co': color};
  factory CashBox.fromJson(Map<String, dynamic> j) =>
      CashBox(id: '${j['i']}', name: '${j['n'] ?? ''}', kind: '${j['k'] ?? 'cash'}', color: (j['co'] as num?)?.toInt() ?? 0xFF2E8B63);
}

/// One way the shop takes money: a bank or a wallet with his number in it, or a link that pays him.
class PayWay {
  final String id;
  String name, value, url, country;
  int color;

  /// His own picture for this way (his bank's mark, or the code to scan), small, as text.
  String img;
  PayWay({required this.id, required this.name, this.value = '', this.url = '', this.country = '', this.color = 0xFF1E5546, this.img = ''});
  Map<String, dynamic> toJson() =>
      {'i': id, 'n': name, if (value.isNotEmpty) 'v': value, if (url.isNotEmpty) 'u': url, if (country.isNotEmpty) 'cc': country, 'co': color, if (img.isNotEmpty) 'im': img};
  factory PayWay.fromJson(Map<String, dynamic> j) => PayWay(
      id: '${j['i']}',
      name: '${j['n'] ?? ''}',
      value: '${j['v'] ?? ''}',
      url: '${j['u'] ?? ''}',
      country: '${j['cc'] ?? ''}',
      color: (j['co'] as num?)?.toInt() ?? 0xFF1E5546,
      img: '${j['im'] ?? ''}');
}

/// «سجل التغييرات»: what was written, changed or deleted in each account, kept on this phone,
/// so a line deleted by mistake can be seen and brought back.
class History {
  static final List<Map<String, dynamic>> items = [];
  static const _key = 'hist';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      items
        ..clear()
        ..addAll((jsonDecode(p.getString(_key) ?? '[]') as List).map((e) => Map<String, dynamic>.from(e as Map)));
    } catch (_) {}
  }

  static Timer? _t;

  /// Set while a shop worker's lines are being carried into the book: his name goes on each line of the record.
  static String? by;
  static void add(String kind, String acc, {Map<String, dynamic>? e, Map<String, dynamic>? before, String text = ''}) {
    items.add({'k': kind, 'a': acc, 't': DateTime.now().millisecondsSinceEpoch, if (e != null) 'e': e, if (before != null) 'b': before, if (text.isNotEmpty) 'x': text, if (by != null) 'w': by});
    if (items.length > 2000) items.removeRange(0, items.length - 2000);
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 600), () async {
      try {
        (await SharedPreferences.getInstance()).setString(_key, jsonEncode(items));
      } catch (_) {}
    });
  }

  static List<Map<String, dynamic>> of(String acc) => items.where((m) => m['a'] == acc).toList().reversed.toList();
}

class Entry {
  final String id;
  String acc;
  double amount;
  int dir;
  String cur;
  String note;
  int date;
  String? photo;

  /// Both halves of a transfer between two accounts carry the same mark.
  String? link;
  int created;

  /// What kind of line it is: '' an ordinary one, 'f' what was left of a debt and he let go (مسامحة).
  String kind;

  Entry({
    required this.id,
    required this.acc,
    required this.amount,
    required this.dir,
    required this.cur,
    this.note = '',
    required this.date,
    this.photo,
    this.link,
    required this.created,
    this.kind = '',
  });

  bool get forgiven => kind == 'f';

  double get signed => amount * dir;

  Map<String, dynamic> toJson() => {
        'id': id,
        'a': acc,
        'm': amount,
        'd': dir,
        'c': cur,
        if (note.isNotEmpty) 'n': note,
        't': date,
        if (photo != null) 'p': photo,
        if (link != null) 'l': link,
        'k': created,
        if (kind.isNotEmpty) 'f': kind,
      };

  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        id: j['id'] as String,
        acc: j['a'] as String,
        amount: (j['m'] as num).toDouble(),
        dir: (j['d'] as num).toInt() >= 0 ? kOwedToMe : kIOwe,
        cur: (j['c'] ?? 'دولار') as String,
        note: (j['n'] ?? '') as String,
        date: (j['t'] as num).toInt(),
        photo: j['p'] as String?,
        link: j['l'] as String?,
        created: (j['k'] as num?)?.toInt() ?? (j['t'] as num).toInt(),
        kind: (j['f'] ?? '') as String,
      );
}

class Reminder {
  final String id;
  String acc;
  int date;
  String note;
  bool done;

  /// An instalment: the amount due that day, its currency and which way the payment goes
  /// (he is paid back: -1; he pays: +1), and the plan it belongs to.
  double? amount;
  String? cur;
  int payDir;
  String? plan;

  Reminder({required this.id, required this.acc, required this.date, this.note = '', this.done = false, this.amount, this.cur, this.payDir = -1, this.plan});
  Map<String, dynamic> toJson() => {
        'id': id,
        'a': acc,
        't': date,
        if (note.isNotEmpty) 'n': note,
        if (done) 'ok': 1,
        if (amount != null) 'm': amount,
        if (cur != null) 'c': cur,
        if (amount != null) 'pd': payDir,
        if (plan != null) 'pl': plan,
      };
  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
        id: j['id'] as String,
        acc: j['a'] as String,
        date: (j['t'] as num).toInt(),
        note: (j['n'] ?? '') as String,
        done: j['ok'] == 1,
        amount: (j['m'] as num?)?.toDouble(),
        cur: j['c'] as String?,
        payDir: (j['pd'] as num?)?.toInt() ?? -1,
        plan: j['pl'] as String?,
      );
}

/// What is owed in one currency: to him, by him, and what remains between them.
class Totals {
  double toMe = 0, iOwe = 0;
  double get net => toMe - iOwe;
}

/// Everything he wrote in the book, kept on the phone itself.
class Ledger extends ChangeNotifier {
  Ledger._();
  static final Ledger I = Ledger._();

  static const _key = 'ledger_v1';
  static const _prefsKey = 'ledger_prefs_v1';

  final List<Group> groups = [];
  final List<Account> accounts = [];
  final List<Entry> entries = [];
  final List<Reminder> reminders = [];
  final List<CashLine> cash = [];
  final List<String> cashCats = [];

  /// His boxes besides the first, «نقد» (id '').
  final List<CashBox> boxes = [];

  /// The lines of the box that come back every month.
  final List<Repeat> repeats = [];

  /// The most he wants to spend in a month on each kind, in [defaultCur].
  final Map<String, double> budgets = {};
  final List<PayWay> pays = [];
  List<String> currencies = ['دولار', 'ريال يمني', 'ريال سعودي'];
  String defaultCur = 'دولار';

  // settings
  int themeMode = 0; // 0 as the phone, 1 light, 2 night
  String ownerName = '';
  int sortMode = 0; // 0 latest move, 1 biggest, 2 name, 3 latest to pay, 4 best payers
  bool showInsights = true;
  bool hideZero = false;
  final Set<String> hints = {};
  int lastBackup = 0;

  /// The currency the totals are also shown in at today's price; null when he has not asked for it.
  String? showIn;
  bool lockOn = false;
  bool autoBackup = true;
  bool welcomed = false;
  String lang = 'ar';

  /// «وضع التاجر»: null until he is asked once; the shop's things show only when it is on.
  bool? merchant;
  bool get shop => merchant == true;

  /// The bells of everyone at once; and a word to the customer with every new line (the shop's).
  bool bells = true;
  bool noticeEach = false;

  /// His own ready words for the details of a line, in his order; and words from past lines he hid.
  List<String> myNotes = [];
  Set<String> hiddenNotes = {};

  /// The words shown under «التفاصيل»: his own first, then the ones he wrote most, less what he hid.
  List<String> noteChips(String? acc) => [...myNotes, ...recentNotes(acc, max: 14).where((n) => !myNotes.contains(n) && !hiddenNotes.contains(n)).take(8)];
  void setMerchant(bool v) {
    merchant = v;
    savePrefs();
  }

  /// Changes the language of the app; the groups made by the app at first keep up with it.
  void setLang(String v) {
    const made = ['عام', 'موردين', 'عائلة'];
    final before = {for (final k in made) tr(k): k};
    lang = v;
    for (final g in groups) {
      final k = before[g.name];
      if (k != null) g.name = tr(k);
    }
    savePrefs();
    _changed();
  }

  /// How he speaks a line: '' not chosen yet, 'system' the phone's own recognition, 'whisper' the strong one.
  String voiceMode = '';

  SharedPreferences? _sp;
  Timer? _saveT;
  bool loaded = false;

  /// The balances of every account, worked out once after each change.
  final Map<String, Map<String, double>> _bal = {};
  final Map<String, int> _count = {};
  final Map<String, int> _last = {};

  Future<void> load() async {
    _sp = await SharedPreferences.getInstance();
    final raw = _sp!.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        _fromJson(jsonDecode(raw) as Map<String, dynamic>, replace: true);
      } catch (_) {}
    }
    final p = _sp!.getString(_prefsKey);
    if (p != null) {
      try {
        final j = jsonDecode(p) as Map<String, dynamic>;
        themeMode = (j['theme'] as num?)?.toInt() ?? 0;
        ownerName = (j['owner'] ?? '') as String;
        sortMode = (j['sort'] as num?)?.toInt() ?? 0;
        showInsights = j['ins'] != 0;
        hideZero = j['hz'] == 1;
        hints.addAll(((j['hints'] ?? const []) as List).cast<String>());
        lastBackup = (j['bk'] as num?)?.toInt() ?? 0;
        showIn = j['in'] as String?;
        lockOn = j['lock'] == 1;
        autoBackup = j['ab'] != 0;
        welcomed = j['wel'] == 1;
        lang = (j['lang'] ?? 'ar') as String;
        merchant = j['mm'] == null ? null : j['mm'] == 1;
        bells = j['bl'] != 0;
        noticeEach = j['ne'] == 1;
        myNotes = ((j['mn'] ?? const []) as List).map((x) => '$x').toList();
        hiddenNotes = ((j['hn'] ?? const []) as List).map((x) => '$x').toSet();
        voiceMode = (j['vm'] ?? '') as String;
      } catch (_) {}
    }
    if (p == null) {
      // a new book opens in the phone's own language when the app has it
      try {
        final code = PlatformDispatcher.instance.locale.languageCode;
        if (kLangs.any((x) => x.$1 == code)) lang = code;
      } catch (_) {}
    }
    if (groups.isEmpty) {
      groups.addAll([Group('g0', tr('عام')), Group(newId(), tr('موردين')), Group(newId(), tr('عائلة'))]);
    }
    _recount();
    loaded = true;
    notifyListeners();
    _snapshot();
  }

  // ───────────────────────── the automatic copies ─────────────────────────

  static const _snap = 'snap_';

  /// Once a day the whole book is copied aside on the phone, and the last seven copies are kept:
  /// a line deleted by mistake, or a bad restore, can be undone from them.
  Future<void> _snapshot() async {
    if (!autoBackup || entries.isEmpty) return;
    final sp = _sp ?? await SharedPreferences.getInstance();
    final d = DateTime.now();
    final key = '$_snap${d.year}${two(d.month)}${two(d.day)}';
    if (sp.containsKey(key)) return;
    await sp.setString(key, jsonEncode(toJson()));
    final keys = sp.getKeys().where((k) => k.startsWith(_snap)).toList()..sort();
    while (keys.length > 7) {
      await sp.remove(keys.removeAt(0));
    }
  }

  /// The daily copies kept on the phone, newest first: their day, and how many lines each holds.
  Future<List<(String, DateTime, int)>> snapshots() async {
    final sp = _sp ?? await SharedPreferences.getInstance();
    final out = <(String, DateTime, int)>[];
    for (final k in sp.getKeys().where((k) => k.startsWith(_snap))) {
      final t = k.substring(_snap.length);
      if (t.length != 8) continue;
      final d = DateTime(int.parse(t.substring(0, 4)), int.parse(t.substring(4, 6)), int.parse(t.substring(6, 8)));
      var n = 0;
      try {
        n = ((jsonDecode(sp.getString(k) ?? '{}') as Map)['entries'] as List?)?.length ?? 0;
      } catch (_) {}
      out.add((k, d, n));
    }
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }

  Future<bool> restoreSnapshot(String key) async {
    final sp = _sp ?? await SharedPreferences.getInstance();
    final raw = sp.getString(key);
    return raw != null && restore(raw);
  }

  void _fromJson(Map<String, dynamic> j, {required bool replace}) {
    if (replace) {
      groups.clear();
      accounts.clear();
      entries.clear();
      reminders.clear();
      cash.clear();
      pays.clear();
      cashCats.clear();
      boxes.clear();
      repeats.clear();
      budgets.clear();
    }
    final gs = [for (final g in (j['groups'] ?? const []) as List) Group.fromJson(g as Map<String, dynamic>)];
    final accs = [for (final a in (j['accounts'] ?? const []) as List) Account.fromJson(a as Map<String, dynamic>)];
    final es = [for (final e in (j['entries'] ?? const []) as List) Entry.fromJson(e as Map<String, dynamic>)];
    final rs = [for (final r in (j['reminders'] ?? const []) as List) Reminder.fromJson(r as Map<String, dynamic>)];
    groups.addAll(gs.where((g) => !groups.any((x) => x.id == g.id)));
    accounts.addAll(accs.where((a) => !accounts.any((x) => x.id == a.id)));
    final have = {for (final e in entries) e.id};
    entries.addAll(es.where((e) => !have.contains(e.id)));
    reminders.addAll(rs.where((r) => !reminders.any((x) => x.id == r.id)));
    final cs0 = [for (final c in (j['cash'] ?? const []) as List) CashLine.fromJson(Map<String, dynamic>.from(c as Map))];
    cash.addAll(cs0.where((c) => !cash.any((x) => x.id == c.id)));
    final ps0 = [for (final c in (j['pays'] ?? const []) as List) PayWay.fromJson(Map<String, dynamic>.from(c as Map))];
    pays.addAll(ps0.where((c) => !pays.any((x) => x.id == c.id)));
    final bx0 = [for (final c in (j['boxes'] ?? const []) as List) CashBox.fromJson(Map<String, dynamic>.from(c as Map))];
    boxes.addAll(bx0.where((c) => !boxes.any((x) => x.id == c.id)));
    final rp0 = [for (final c in (j['repeats'] ?? const []) as List) Repeat.fromJson(Map<String, dynamic>.from(c as Map))];
    repeats.addAll(rp0.where((c) => !repeats.any((x) => x.id == c.id)));
    for (final e in ((j['budgets'] ?? const {}) as Map).entries) {
      final v = (e.value as num?)?.toDouble();
      if (v != null && v > 0) budgets['${e.key}'] = v;
    }
    for (final c in ((j['cashCats'] ?? const []) as List).cast<String>()) {
      if (!cashCats.contains(c)) cashCats.add(c);
    }
    final cs = ((j['currencies'] ?? const []) as List).cast<String>();
    for (final c in cs) {
      if (!currencies.contains(c)) currencies.add(c);
    }
    if (replace && cs.isNotEmpty) currencies = List.of(cs);
    final d = j['defaultCur'] as String?;
    if (d != null && currencies.contains(d)) defaultCur = d;
  }

  Map<String, dynamic> toJson() => {
        'app': 'smart-ledger',
        'v': 1,
        'at': DateTime.now().millisecondsSinceEpoch,
        'groups': [for (final g in groups) g.toJson()],
        'accounts': [for (final a in accounts) a.toJson()],
        'entries': [for (final e in entries) e.toJson()],
        'reminders': [for (final r in reminders) r.toJson()],
        if (cash.isNotEmpty) 'cash': [for (final c in cash) c.toJson()],
        if (cashCats.isNotEmpty) 'cashCats': cashCats,
        if (boxes.isNotEmpty) 'boxes': [for (final b in boxes) b.toJson()],
        if (repeats.isNotEmpty) 'repeats': [for (final r in repeats) r.toJson()],
        if (budgets.isNotEmpty) 'budgets': budgets,
        if (pays.isNotEmpty) 'pays': [for (final c in pays) c.toJson()],
        'currencies': currencies,
        'defaultCur': defaultCur,
      };

  /// Writes the book a moment after the last change, so many quick changes cost one write.
  void _changed() {
    _recount();
    notifyListeners();
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 250), saveNow);
  }

  Future<void> saveNow() async {
    _saveT?.cancel();
    final sp = _sp ?? await SharedPreferences.getInstance();
    await sp.setString(_key, jsonEncode(toJson()));
    onSaved?.call();
    onPlan?.call();
  }

  /// Told after each save (keeping the book in his account listens here).
  static void Function()? onSaved;

  /// Told after each save too: the reminders are planned again on the phone.
  static void Function()? onPlan;

  void savePrefs() {
    notifyListeners();
    _sp?.setString(
        _prefsKey,
        jsonEncode({
          'theme': themeMode,
          'owner': ownerName,
          'sort': sortMode,
          'ins': showInsights ? 1 : 0,
          'hz': hideZero ? 1 : 0,
          'hints': hints.toList(),
          'bk': lastBackup,
          if (showIn != null) 'in': showIn,
          'lock': lockOn ? 1 : 0,
          'ab': autoBackup ? 1 : 0,
          'wel': welcomed ? 1 : 0,
          'lang': lang,
          if (merchant != null) 'mm': merchant! ? 1 : 0,
          'bl': bells ? 1 : 0,
          'ne': noticeEach ? 1 : 0,
          if (myNotes.isNotEmpty) 'mn': myNotes,
          if (hiddenNotes.isNotEmpty) 'hn': hiddenNotes.toList(),
          'vm': voiceMode,
        }));
  }

  void seeHint(String id) {
    hints.add(id);
    savePrefs();
  }

  void _recount() {
    _bal.clear();
    _count.clear();
    _last.clear();
    for (final e in entries) {
      final m = _bal.putIfAbsent(e.acc, () => {});
      m[e.cur] = (m[e.cur] ?? 0) + e.signed;
      _count[e.acc] = (_count[e.acc] ?? 0) + 1;
      if ((_last[e.acc] ?? 0) < e.date) _last[e.acc] = e.date;
    }
    // what is left after rounding (0.0000001) counts as nothing
    for (final m in _bal.values) {
      m.updateAll((_, v) => v.abs() < 0.005 ? 0 : v);
    }
  }

  // ───────────────────────── reading ─────────────────────────

  Account? account(String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Group? group(String id) {
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  Map<String, double> balances(String acc) => _bal[acc] ?? const {};
  int countOf(String acc) => _count[acc] ?? 0;
  int lastMove(String acc) => _last[acc] ?? account(acc)?.created ?? 0;

  /// The balance shown first for an account: its own currency, or the largest one when that is empty.
  (String, double) mainBalance(Account a) {
    final b = balances(a.id);
    final own = b[a.cur] ?? 0;
    if (own != 0 || b.isEmpty) return (a.cur, own);
    var best = MapEntry(a.cur, 0.0);
    for (final e in b.entries) {
      if (e.value.abs() > best.value.abs()) best = e;
    }
    return (best.key, best.value);
  }

  bool isSettled(String acc) => balances(acc).values.every((v) => v == 0);

  List<Entry> entriesOf(String acc) {
    final l = entries.where((e) => e.acc == acc).toList();
    l.sort((a, b) => a.date != b.date ? a.date.compareTo(b.date) : a.created.compareTo(b.created));
    return l;
  }

  List<Account> accountsIn(String? groupId, {bool archived = false}) {
    final l = accounts.where((a) => a.archived == archived && (groupId == null || a.groupId == groupId)).toList();
    l.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      switch (sortMode) {
        case 1:
          return mainBalance(b).$2.abs().compareTo(mainBalance(a).$2.abs());
        case 2:
          return a.name.compareTo(b.name);
        case 3:
          // the longest without a move, among those who owe him
          final da = mainBalance(a).$2 > 0, db = mainBalance(b).$2 > 0;
          if (da != db) return da ? -1 : 1;
          return lastMove(a.id).compareTo(lastMove(b.id));
        case 4:
          // those who paid back the most of what they took
          double r(Account x) {
            final (lent, paid) = lentAndPaid(x.id, mainBalance(x).$1);
            if (lent <= 0) return isSettled(x.id) ? 1.0 : 0.0;
            return paid / lent;
          }
          return r(b).compareTo(r(a));
        default:
          return lastMove(b.id).compareTo(lastMove(a.id));
      }
    });
    return l;
  }

  /// What is owed to him and by him in each currency, for one group or for the whole book.
  Map<String, Totals> totals({String? groupId}) {
    final out = <String, Totals>{};
    for (final a in accounts) {
      if (a.archived && groupId == null) continue;
      if (groupId != null && a.groupId != groupId) continue;
      for (final e in balances(a.id).entries) {
        final t = out.putIfAbsent(e.key, () => Totals());
        if (e.value > 0) t.toMe += e.value;
        if (e.value < 0) t.iOwe += -e.value;
      }
    }
    out.removeWhere((_, t) => t.toMe == 0 && t.iOwe == 0);
    return out;
  }

  /// The words he wrote before for this account (and then for any), most used first: for quick picking.
  List<String> recentNotes(String? acc, {int max = 8}) {
    final freq = <String, int>{};
    final last = <String, int>{};
    for (final e in entries) {
      final n = e.note.trim();
      if (n.isEmpty || n.length > 40) continue;
      final w = (acc != null && e.acc == acc) ? 3 : 1;
      freq[n] = (freq[n] ?? 0) + w;
      if ((last[n] ?? 0) < e.date) last[n] = e.date;
    }
    final l = freq.keys.toList()..sort((a, b) => freq[b] != freq[a] ? freq[b]!.compareTo(freq[a]!) : last[b]!.compareTo(last[a]!));
    return l.take(max).toList();
  }

  /// The account with this name, written any way (أ/ا، ة/ه، ى/ي and spaces are the same).
  Account? findByName(String name) {
    final k = normName(name);
    for (final a in accounts) {
      if (normName(a.name) == k) return a;
    }
    return null;
  }

  // ───────────────────────── writing ─────────────────────────

  Account addAccount(String name, {String? groupId, String? cur, String phone = ''}) {
    final a = Account(
      id: newId(),
      name: name.trim(),
      groupId: groupId ?? groups.first.id,
      cur: cur ?? defaultCur,
      phone: phone,
      created: DateTime.now().millisecondsSinceEpoch,
    );
    accounts.add(a);
    _changed();
    return a;
  }

  void touch() => _changed();

  // What a worker of the shop wrote from his own phone, carried into the owner's book.
  /// A new customer, under the mark the worker's phone gave him.
  bool putAccount(String id, String name, String phone) {
    if (id.isEmpty || name.trim().isEmpty || account(id) != null) return false;
    accounts.add(Account(id: id, name: name.trim(), groupId: groups.first.id, cur: defaultCur, phone: phone, created: DateTime.now().millisecondsSinceEpoch));
    History.add('newacc', id, text: name.trim());
    _changed();
    return true;
  }

  /// A new line, under its own mark (so the same line is never written twice).
  bool putEntry(Entry e) {
    if (account(e.acc) == null || e.amount <= 0 || entries.any((x) => x.id == e.id)) return false;
    entries.add(e);
    if (!currencies.contains(e.cur)) currencies.add(e.cur);
    History.add('add', e.acc, e: e.toJson());
    _changed();
    onWrite?.call();
    return true;
  }

  /// A line changed: its amount, side, currency, note and date.
  bool changeEntry(Map<String, dynamic> j) {
    final i = entries.indexWhere((x) => x.id == j['id']);
    if (i < 0) return false;
    final x = entries[i], n = Entry.fromJson(j);
    if (n.amount <= 0) return false;
    final before = x.toJson();
    x
      ..amount = n.amount
      ..dir = n.dir
      ..cur = n.cur
      ..note = n.note
      ..date = n.date;
    if (!currencies.contains(x.cur)) currencies.add(x.cur);
    History.add('edit', x.acc, e: x.toJson(), before: before);
    _changed();
    return true;
  }

  /// Brings back a line deleted before (from «سجل التغييرات»), if it is not already there.
  bool bringBack(Map<String, dynamic> j) {
    final e = Entry.fromJson(j);
    if (entries.any((x) => x.id == e.id) || account(e.acc) == null) return false;
    entries.add(e);
    History.add('back', e.acc, e: e.toJson());
    _changed();
    return true;
  }

  void deleteAccount(String id) {
    accounts.removeWhere((a) => a.id == id);
    entries.removeWhere((e) => e.acc == id);
    reminders.removeWhere((r) => r.acc == id);
    _changed();
  }

  /// Puts two accounts together: every line of [from] moves into [into].
  void mergeAccounts(String from, String into) {
    History.add('merge', into, text: account(from)?.name ?? '');
    for (final e in entries) {
      if (e.acc == from) e.acc = into;
    }
    for (final r in reminders) {
      if (r.acc == from) r.acc = into;
    }
    accounts.removeWhere((a) => a.id == from);
    _changed();
  }

  /// Told of every new line (the count of the free lines listens here).
  static void Function()? onWrite;

  /// Told of every new line written by his hand (sending it to the person by itself listens here).
  static void Function(Entry e)? onNewLine;

  Entry addEntry({required String acc, required double amount, required int dir, required String cur, String note = '', int? date, String? photo, String? link, String kind = ''}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final e = Entry(id: newId(), acc: acc, amount: amount, dir: dir, cur: cur, note: note.trim(), date: date ?? now, photo: photo, link: link, created: now, kind: kind);
    entries.add(e);
    if (!currencies.contains(cur)) currencies.add(cur);
    History.add('add', acc, e: e.toJson());
    _changed();
    onWrite?.call();
    return e;
  }

  void deleteEntry(Entry e) {
    for (final x in entries.where((x) => e.link != null ? x.link == e.link : x.id == e.id)) {
      History.add('del', x.acc, e: x.toJson());
    }
    if (e.link != null) {
      entries.removeWhere((x) => x.link == e.link);
    } else {
      entries.removeWhere((x) => x.id == e.id);
    }
    _changed();
  }

  /// Moves an amount from one account to another: two lines that belong together.
  void transfer({required String from, required String to, required double amount, required String cur, String note = '', int? date}) {
    final link = newId();
    final fa = account(from)?.name ?? '';
    final ta = account(to)?.name ?? '';
    final n = note.trim();
    // what he takes from the first is owed to him by the second
    addEntry(acc: from, amount: amount, dir: kIOwe, cur: cur, note: n.isEmpty ? tr('تحويل إلى {0}', [ta]) : tr('{0} (تحويل إلى {1})', [n, ta]), date: date, link: link);
    addEntry(acc: to, amount: amount, dir: kOwedToMe, cur: cur, note: n.isEmpty ? tr('تحويل من {0}', [fa]) : tr('{0} (تحويل من {1})', [n, fa]), date: date, link: link);
  }

  /// Brings an account to nothing in every currency with one closing line each.
  void settle(String acc, {String? note}) {
    note ??= tr('إغلاق الرصيد');
    for (final e in Map.of(balances(acc)).entries) {
      if (e.value == 0) continue;
      addEntry(acc: acc, amount: e.value.abs(), dir: e.value > 0 ? kIOwe : kOwedToMe, cur: e.key, note: note);
    }
  }

  /// He lets go of what is left of the debt: a line of the kind «مسامحة» in each currency closes it.
  /// It is kept apart, so it is never counted as if he was paid.
  void forgive(String acc, {String? note}) {
    note ??= tr('مسامحة في الباقي');
    for (final e in Map.of(balances(acc)).entries) {
      if (e.value <= 0) continue;
      addEntry(acc: acc, amount: e.value, dir: kIOwe, cur: e.key, note: note, kind: 'f');
    }
  }

  /// What was lent and what came back of it in one currency, for the payment bar: the lines that
  /// grew the debt, and those that paid it (a forgiving is not a payment).
  (double, double) lentAndPaid(String acc, String cur) {
    var bal = 0.0, lent = 0.0, paid = 0.0;
    for (final e in entriesOf(acc).where((e) => e.cur == cur)) {
      final before = bal;
      bal += e.signed;
      if (bal.abs() < 0.005) bal = 0;
      // a fresh start when the debt was nothing before, or turned to the other side
      if (before == 0 || bal == 0 || (before > 0) != (bal > 0)) {
        lent = bal.abs();
        paid = 0;
        continue;
      }
      if (bal.abs() > before.abs()) {
        lent += bal.abs() - before.abs();
      } else if (!e.forgiven) {
        paid += before.abs() - bal.abs();
      }
    }
    if (bal == 0) return (0, 0);
    return (lent, paid);
  }

  /// Writes the repeating lines of the box whose day has come, once a month each.
  bool runRepeats() {
    final now = DateTime.now();
    var wrote = false;
    for (final r in repeats) {
      // from the month after the last written, up to this month, each month whose day has come
      var y = r.last == 0 ? now.year : r.last ~/ 100, m = r.last == 0 ? now.month : r.last % 100 + 1;
      if (r.last == 0 && now.day < r.day) {
        r.last = now.month == 1 ? (now.year - 1) * 100 + 12 : now.year * 100 + now.month - 1;
        continue;
      }
      while (true) {
        if (m > 12) {
          y++;
          m = 1;
        }
        final at = DateTime(y, m, r.day, 9);
        if (at.isAfter(now)) break;
        cash.add(CashLine(
            id: newId(), date: at.millisecondsSinceEpoch, amount: r.amount, income: r.income, cur: r.cur, cat: r.cat, note: r.note, box: r.box, who: r.who, rec: r.id));
        r.last = y * 100 + m;
        wrote = true;
        m++;
      }
    }
    if (wrote) _changed();
    return wrote;
  }

  /// The same entry already written a moment ago (same account, amount, direction): probably a double tap.
  bool looksRepeated(String acc, double amount, int dir, String cur) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return entries.any((e) => e.acc == acc && e.amount == amount && e.dir == dir && e.cur == cur && now - e.created < 3 * 60 * 1000);
  }

  void addReminder(String acc, DateTime when, String note) {
    reminders.add(Reminder(id: newId(), acc: acc, date: when.millisecondsSinceEpoch, note: note));
    _changed();
  }

  /// Splits [total] into [count] instalments, one every [months] month(s) from [first].
  /// The last one takes what rounding left over.
  void addInstalments({required String acc, required double total, required int count, required DateTime first, required String cur, required int payDir, int months = 1}) {
    final plan = newId();
    final each = (total / count * 100).floorToDouble() / 100;
    for (var i = 0; i < count; i++) {
      final d = DateTime(first.year, first.month + i * months, first.day, 9);
      final amt = i == count - 1 ? ((total - each * (count - 1)) * 100).roundToDouble() / 100 : each;
      reminders.add(Reminder(id: newId(), acc: acc, date: d.millisecondsSinceEpoch, note: tr('القسط {0} من {1}', [i + 1, count]), amount: amt, cur: cur, payDir: payDir, plan: plan));
    }
    _changed();
  }

  /// The instalment was paid: its line is written in the account and the reminder is done.
  void payInstalment(Reminder r) {
    if (r.amount == null) return;
    addEntry(acc: r.acc, amount: r.amount!, dir: r.payDir, cur: r.cur ?? defaultCur, note: r.note.isEmpty ? tr('سداد قسط') : tr('سداد {0}', [r.note]));
    r.done = true;
    _changed();
  }

  void deleteReminder(String id) {
    reminders.removeWhere((r) => r.id == id);
    _changed();
  }

  /// Takes a backup: replaces everything, or adds what is missing.
  bool restore(String json, {bool replace = true}) {
    try {
      final j = jsonDecode(json) as Map<String, dynamic>;
      if (j['entries'] is! List || j['accounts'] is! List) return false;
      _fromJson(j, replace: replace);
      if (groups.isEmpty) groups.add(Group('g0', tr('عام')));
      _changed();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Fills the book with a few made-up accounts, used only to take the pictures of the welcome pages
  /// (the website opened with «?shot=»). Nothing of his is touched: that page has its own storage.
  void fillDemo(String language) {
    lang = language;
    welcomed = true;
    lockOn = false;
    ownerName = '';
    groups
      ..clear()
      ..addAll([Group('g0', tr('عام')), Group('g1', tr('موردين')), Group('g2', tr('عائلة'))]);
    accounts.clear();
    entries.clear();
    reminders.clear();
    final now = DateTime.now();
    int ago(int days, [int h = 10]) => DateTime(now.year, now.month, now.day - days, h, 15).millisecondsSinceEpoch;
    // names of the people of each language, for the store's pictures
    final nm = kDemoNames[language] ?? kDemoNames['ar']!;
    final mo = addAccount(nm[0], groupId: 'g2', cur: 'دولار');
    final sa = addAccount(nm[1], groupId: 'g2', cur: 'دولار');
    final na = addAccount(nm[2], groupId: 'g0', cur: 'دولار');
    final ab = addAccount(nm[3], groupId: 'g1', cur: 'ريال سعودي');
    final kh = addAccount(nm[4], groupId: 'g0', cur: 'ريال يمني');
    addEntry(acc: mo.id, amount: 1500, dir: kOwedToMe, cur: 'دولار', note: tr('سلفة'), date: ago(40));
    addEntry(acc: mo.id, amount: 300, dir: kIOwe, cur: 'دولار', note: tr('سداد قسط'), date: ago(1));
    addEntry(acc: sa.id, amount: 200, dir: kIOwe, cur: 'ريال سعودي', note: tr('حق باقة شهر'), date: ago(0, 9));
    addEntry(acc: sa.id, amount: 35, dir: kIOwe, cur: 'دولار', note: tr('حق التلفون'), date: ago(3));
    addEntry(acc: na.id, amount: 60, dir: kOwedToMe, cur: 'دولار', note: tr('حق باقة شهر'), date: ago(20));
    addEntry(acc: na.id, amount: 360, dir: kIOwe, cur: 'دولار', note: tr('براج حق الشرايح'), date: ago(12));
    addEntry(acc: na.id, amount: 300, dir: kOwedToMe, cur: 'دولار', note: tr('حق التلفون'), date: ago(6));
    addEntry(acc: na.id, amount: 500, dir: kOwedToMe, cur: 'دولار', note: tr('حق التلفون'), date: ago(2));
    addEntry(acc: na.id, amount: 50, dir: kOwedToMe, cur: 'دولار', note: tr('حق الباقة'), date: ago(0, 11));
    addEntry(acc: ab.id, amount: 10, dir: kOwedToMe, cur: 'ريال سعودي', note: tr('حق الباقة'), date: ago(31));
    addEntry(acc: kh.id, amount: 25000, dir: kOwedToMe, cur: 'ريال يمني', note: tr('حق الشرايح'), date: ago(5));
    na.phone = '967700000000';
    addInstalments(acc: mo.id, total: 1200, count: 6, first: DateTime(now.year, now.month, now.day - 30), cur: 'دولار', payDir: kIOwe);
    for (final r in reminders.take(1)) {
      r.done = true;
    }
    addReminder(ab.id, DateTime(now.year, now.month, now.day + 4, 9), tr('حق الباقة'));
    // the shop's side: merchant mode, its ways of payment, and this month's cashbox
    merchant = true;
    pays
      ..clear()
      ..addAll([
        for (final (i, w) in (kDemoPays[language] ?? kDemoPays['ar']!).indexed) PayWay(id: 'p$i', name: w.$1, value: w.$2, color: payColor(w.$1)),
      ]);
    cash.clear();
    boxes
      ..clear()
      ..addAll([
        CashBox(id: 'b1', name: (kDemoPays[language] ?? kDemoPays['ar']!)[0].$1, kind: 'bank', color: 0xFF30B0C7),
        CashBox(id: 'b2', name: (kDemoPays[language] ?? kDemoPays['ar']!)[1].$1, kind: 'wallet', color: 0xFF007AFF),
      ]);
    var ci = 0;
    void c(int d, double a, bool inc, String cat, String note, [String box = '', String who = '']) => cash.add(CashLine(
        id: 'c${ci++}',
        date: DateTime(now.year, now.month, (now.day - d).clamp(1, 28), 11 + d % 7, 10 + d * 3 % 50).millisecondsSinceEpoch,
        amount: a,
        income: inc,
        cur: 'دولار',
        cat: cat,
        note: note,
        box: box,
        who: who));
    final nm2 = kDemoNames[language] ?? kDemoNames['ar']!;
    c(0, 1250, true, 'مبيعات', tr('مبيعات اليوم'));
    c(1, 530, false, 'إيجار', tr('إيجار المحل'), 'b1');
    c(2, 180, false, 'كهرباء', '', 'b1');
    c(3, 940, true, 'مبيعات', tr('مبيعات اليوم'), 'b2');
    c(5, 400, false, 'بضاعة', '', '', nm2[3]);
    c(6, 75, false, 'إنترنت وهاتف', '', 'b2');
    c(8, 1600, true, 'مبيعات', tr('مبيعات اليوم'), 'b1');
    c(9, 300, false, 'رواتب', '');
    c(11, 260, false, 'بضاعة', '', 'b1', nm2[3]);
    c(12, 45, false, 'صيانة', '');
    _changed();
  }

  void wipe() {
    groups
      ..clear()
      ..add(Group('g0', tr('عام')));
    accounts.clear();
    entries.clear();
    reminders.clear();
    _changed();
  }
}

// ───────────────────────── words and numbers ─────────────────────────

const _arDigits = '٠١٢٣٤٥٦٧٨٩';
const _faDigits = '۰۱۲۳۴۵۶۷۸۹';

/// Any digits written the Arabic-Indic way become 1 2 3, and the Arabic comma/decimal mark become plain ones.
String westDigits(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = _arDigits.indexOf(ch);
    final j = _faDigits.indexOf(ch);
    if (i >= 0) {
      b.write(i);
    } else if (j >= 0) {
      b.write(j);
    } else if (ch == '٫') {
      b.write('.');
    } else if (ch == '٬' || ch == '،') {
      b.write(ch == '،' ? '،' : ',');
    } else {
      b.write(ch);
    }
  }
  return b.toString();
}

/// A name the way it is compared: the hamzas, taa marbuta, alif maqsura, tatweel and marks are made one.
String normName(String s) {
  var t = s.trim().toLowerCase();
  t = t.replaceAll(RegExp('[ً-ْـ]'), '');
  t = t.replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ة', 'ه').replaceAll('ى', 'ي').replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');
  return t.replaceAll(RegExp(r'\s+'), ' ');
}

/// 1,234.5 — thousands marked, at most two decimals, none when whole.
String money(double v, {bool sign = false}) {
  final neg = v < 0;
  final a = v.abs();
  final whole = a.truncate();
  var frac = ((a - whole) * 100).round();
  var w = whole;
  if (frac == 100) {
    w += 1;
    frac = 0;
  }
  final s = w.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  var out = b.toString();
  if (frac > 0) out += '.${frac.toString().padLeft(2, '0').replaceAll(RegExp(r'0$'), '')}';
  if (sign && neg) out = '-$out';
  return out;
}

String two(int n) => n.toString().padLeft(2, '0');
String dateText(DateTime d) => '${two(d.day)}-${two(d.month)}-${d.year}';
String timeText(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

List<String> get kMonths => [tr('يناير'), tr('فبراير'), tr('مارس'), tr('أبريل'), tr('مايو'), tr('يونيو'), tr('يوليو'), tr('أغسطس'), tr('سبتمبر'), tr('أكتوبر'), tr('نوفمبر'), tr('ديسمبر')];
String monthText(DateTime d) => '${kMonths[d.month - 1]} ${d.year}';

/// «اليوم»، «أمس»، «قبل 5 أيام»، «قبل شهرين»…
String agoText(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days <= 0) return tr('اليوم');
  if (days == 1) return tr('أمس');
  if (days == 2) return tr('قبل يومين');
  if (days < 11) return tr('قبل {0} أيام', [days]);
  if (days < 30) return tr('قبل {0} يومًا', [days]);
  final m = (days / 30).floor();
  if (m == 1) return tr('قبل شهر');
  if (m == 2) return tr('قبل شهرين');
  if (m < 11) return tr('قبل {0} أشهر', [m]);
  if (m < 12) return tr('قبل {0} شهرًا', [m]);
  final y = (days / 365).floor();
  if (y <= 1) return tr('قبل سنة');
  if (y == 2) return tr('قبل سنتين');
  return tr('قبل {0} سنوات', [y]);
}

/// How a balance reads in words.
String balanceWords(double v) => v > 0 ? tr('عنده لك') : (v < 0 ? tr('عندك له') : tr('الحساب خالص'));

@visibleForTesting
void resetLedgerForTests() {
  Ledger.I.groups.clear();
  Ledger.I.accounts.clear();
  Ledger.I.entries.clear();
  Ledger.I.reminders.clear();
}


/// The made-up people of the store's pictures, by language: two brothers, a customer, a supplier, another customer.
const kDemoNames = <String, List<String>>{
  'ar': ['محمد أخي', 'صالح أخي', 'ناصر', 'أبو جمعة', 'خالد المعزبي'],
  'en': ['Mike (brother)', 'Steve (brother)', 'John Carter', 'Smith Supplies', 'David Miller'],
  'ur': ['عمران بھائی', 'بلال بھائی', 'احمد رضا', 'حاجی صاحب', 'عثمان خان'],
  'hi': ['राहुल भाई', 'अमित भाई', 'सुरेश कुमार', 'गुप्ता ट्रेडर्स', 'विजय शर्मा'],
  'bn': ['রাকিব ভাই', 'সুমন ভাই', 'করিম উদ্দিন', 'রহমান স্টোর', 'জসিম মিয়া'],
  'zh': ['王伟（哥哥）', '李强（弟弟）', '张明', '刘记批发', '陈刚'],
  'tr': ['Mehmet abi', 'Ahmet abi', 'Mustafa Yılmaz', 'Kaya Toptan', 'Emre Demir'],
  'fr': ['Pierre (frère)', 'Luc (frère)', 'Jean Martin', 'Dupont Grossiste', 'Thomas Bernard'],
  'id': ['Budi (kakak)', 'Andi (adik)', 'Agus Santoso', 'Toko Sejahtera', 'Rudi Hartono'],
};

/// The shop's ways of payment in the pictures, by language: (name, made-up number).
const kDemoPays = <String, List<(String, String)>>{
  'ar': [('بنك الكريمي', '3012 4455 7781'), ('جيب', '777 123 456'), ('PayPal', 'shop@example.com')],
  'en': [('Zelle', '(313) 555-0142'), ('Cash App', '\$JohnsStore'), ('PayPal', 'shop@example.com')],
  'ur': [('JazzCash', '0300 1234567'), ('Easypaisa', '0345 7654321'), ('Meezan Bank', 'PK36 MEZN 0001 2345')],
  'hi': [('UPI', 'shop@upi'), ('PhonePe', '98765 43210'), ('State Bank of India', '3012 4455 778')],
  'bn': [('bKash', '01712-345678'), ('Nagad', '01812-345678'), ('Rocket', '01912-345678')],
  'zh': [('Alipay 支付宝', '138 0013 8000'), ('WeChat Pay 微信支付', 'shop_8888'), ('Bank of China 中国银行', '6217 0000 1234')],
  'tr': [('Papara', '1234567890'), ('Ziraat Bankası', 'TR12 0001 0012 3456'), ('İş Bankası', 'TR34 0006 4000 0011')],
  'fr': [('Lydia', '06 12 34 56 78'), ('PayPal', 'boutique@example.com'), ('BNP Paribas', 'FR76 3000 4000 0312')],
  'id': [('DANA', '0812 3456 7890'), ('GoPay', '0813 2222 3333'), ('BCA', '123 456 7890')],
};
