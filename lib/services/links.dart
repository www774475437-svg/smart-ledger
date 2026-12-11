import 'logos.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'account.dart' as me;
import 'perks.dart';
import 'push.dart';

/// One link sent to a customer: to agree the balance ('c') or to send the picture of a payment ('p').
class Link {
  final String id, acc, kind;
  final int at;

  /// 0: sent, waiting for him; 1: he answered.
  int state;
  int repliedAt;

  /// The amount asked for (a payment link), as written.
  String amount;

  /// What he said of each line: 'y' agreed, 'n' objected; and his word on the lines he objected to.
  Map<String, String> marks;
  Map<String, String> notes;
  String note;

  /// The shop's answer to each objection: {k: 'fixed' | 'right', t: word}.
  Map<String, Map<String, dynamic>> answers;

  /// A payment picture waits on this phone to be looked at; and what the shop decided ('y' / 'n').
  bool photo;
  String decided;

  Link({
    required this.id,
    required this.acc,
    required this.kind,
    required this.at,
    this.state = 0,
    this.repliedAt = 0,
    this.amount = '',
    Map<String, String>? marks,
    Map<String, String>? notes,
    this.note = '',
    Map<String, Map<String, dynamic>>? answers,
    this.photo = false,
    this.decided = '',
  })  : marks = marks ?? {},
        notes = notes ?? {},
        answers = answers ?? {};

  bool get waiting => state == 0;
  bool get agreedAll => kind == 'c' && state == 1 && marks.isNotEmpty && marks.values.every((v) => v == 'y');
  Iterable<String> get objected => marks.entries.where((e) => e.value == 'n').map((e) => e.key);

  /// Objections the shop has not answered yet.
  Iterable<String> get open => objected.where((i) => !answers.containsKey(i));

  Map<String, dynamic> toJson() => {
        'i': id,
        'a': acc,
        'k': kind,
        't': at,
        's': state,
        if (repliedAt > 0) 'rt': repliedAt,
        if (amount.isNotEmpty) 'am': amount,
        if (marks.isNotEmpty) 'm': marks,
        if (notes.isNotEmpty) 'n': notes,
        if (note.isNotEmpty) 'g': note,
        if (answers.isNotEmpty) 'w': answers,
        if (photo) 'p': 1,
        if (decided.isNotEmpty) 'd': decided,
      };

  factory Link.fromJson(Map<String, dynamic> j) => Link(
        id: '${j['i']}',
        acc: '${j['a']}',
        kind: '${j['k'] ?? 'c'}',
        at: (j['t'] as num?)?.toInt() ?? 0,
        state: (j['s'] as num?)?.toInt() ?? 0,
        repliedAt: (j['rt'] as num?)?.toInt() ?? 0,
        amount: '${j['am'] ?? ''}',
        marks: {for (final e in ((j['m'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
        notes: {for (final e in ((j['n'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
        note: '${j['g'] ?? ''}',
        answers: {for (final e in ((j['w'] as Map?) ?? const {}).entries) '${e.key}': Map<String, dynamic>.from(e.value as Map)},
        photo: j['p'] == 1,
        decided: '${j['d'] ?? ''}',
      );
}

/// «رابط الإقرار»: the shop sends a link, the customer opens a small page without the app or an
/// account, agrees or objects line by line, and his answer comes back the moment he sends it.
/// One write when the link is made, one read when he opens it, one write when he answers.
class Links extends ChangeNotifier {
  Links._();
  static final Links I = Links._();

  static const page = 'https://www774475437-svg.github.io/smart-ledger/c.html';
  /// So many customers agreeing their whole balance make «تاجر موثوق».
  static const trustAt = 5;
  static const _maxRows = 80;

  final List<Link> items = [];
  /// The accounts whose owners agreed their whole balance through a link.
  final Set<String> agreed = {};
  bool get trusted => agreed.length >= trustAt;

  /// The last thing that arrived, for the page on the screen to say once.
  final ValueNotifier<String> said = ValueNotifier('');

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  String _subUid = '';

  static String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';
  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance.collection('links');

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = jsonDecode(p.getString('links') ?? '[]') as List;
      items
        ..clear()
        ..addAll(raw.map((e) => Link.fromJson(Map<String, dynamic>.from(e as Map))));
      agreed
        ..clear()
        ..addAll(p.getStringList('links_ok') ?? const []);
    } catch (_) {}
    try {
      final p = await SharedPreferences.getInstance();
      final g = jsonDecode(p.getString('links_sig') ?? '{}') as Map;
      g.forEach((k, v) => _sig['$k'] = '$v');
    } catch (_) {}
    notifyListeners();
    FirebaseAuth.instance.authStateChanges().listen((_) => watch());
    watch();
    _hour ??= Timer.periodic(const Duration(hours: 1), (_) => sync());
    Future.delayed(const Duration(minutes: 1), sync);
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      // the answered ones are kept for the record, the oldest dropped past 300
      if (items.length > 300) items.removeRange(0, items.length - 300);
      await p.setString('links', jsonEncode([for (final l in items) l.toJson()]));
      await p.setStringList('links_ok', agreed.toList());
    } catch (_) {}
  }

  List<Link> of(String acc) => items.where((l) => l.acc == acc).toList().reversed.toList();

  /// The latest agreement link of an account, or null.
  Link? lastConfirm(String acc) {
    for (final l in items.reversed) {
      if (l.acc == acc && l.kind == 'c') return l;
    }
    return null;
  }

  /// A payment asked of him and not yet answered, or a picture not yet decided.
  Link? payOpen(String acc) {
    for (final l in items.reversed) {
      if (l.acc == acc && l.kind == 'p' && (l.waiting || (l.photo && l.decided.isEmpty))) return l;
    }
    return null;
  }

  /// What he said of a line in the latest agreement link: 'y', 'n' or null.
  String? markOf(Entry e) => lastConfirm(e.acc)?.marks[e.id];

  /// The objections, newest first: (link, line id).
  List<(Link, String)> get objections => [
        for (final l in items.reversed)
          if (l.kind == 'c' && l.state == 1)
            for (final i in l.objected) (l, i)
      ];

  /// The pictures of payment waiting for the shop's yes or no.
  List<Link> get pictures => items.reversed.where((l) => l.kind == 'p' && l.photo && l.decided.isEmpty).toList();

  /// Sent three days ago or more and not answered: the shop is told to send again.
  List<Link> get silent {
    final edge = DateTime.now().millisecondsSinceEpoch - 3 * 86400000;
    final seen = <String>{};
    return [
      for (final l in items.reversed)
        if (seen.add('${l.acc}${l.kind}') && l.waiting && l.at < edge && Ledger.I.account(l.acc) != null) l
    ];
  }

  /// His bell is on (and the bells are not all off).
  static bool rings(String acc) => Ledger.I.bells && !(Ledger.I.account(acc)?.mute ?? false);

  /// How many things wait for the shop to look at (of those whose bell is on).
  int get waitingCount => objections.where((o) => rings(o.$1.acc) && o.$1.open.contains(o.$2)).length + pictures.where((l) => rings(l.acc)).length;

  static String shop() {
    final s = Perks.I.shopName.trim();
    return s.isNotEmpty ? s : me.Account.I.name;
  }

  static String balanceLine(Account a) {
    final b = Ledger.I.balances(a.id).entries.where((e) => e.value != 0).map((e) => '${balanceWords(e.value)} ${money(e.value.abs())} ${curName(e.key)}').join(tr('، '));
    return b.isEmpty ? tr('الحساب خالص') : b;
  }

  /// The customer reads «عندك» where the shop reads «عنده لك».
  static String balanceForHim(Account a) {
    final b = Ledger.I.balances(a.id).entries.where((e) => e.value != 0).map((e) => '${e.value > 0 ? tr('عليك') : tr('لك')} ${money(e.value.abs())} ${curName(e.key)}').join(tr('، '));
    return b.isEmpty ? tr('الحساب خالص') : b;
  }

  Map<String, dynamic> _snapshot(Account a) {
    final es = Ledger.I.entriesOf(a.id).toList()..sort((x, y) => x.date.compareTo(y.date));
    final rows = es.length > _maxRows ? es.sublist(es.length - _maxRows) : es;
    return {
      'b': balanceForHim(a),
      // the shop's ways of taking money, for him to copy and pay by
      'pm': [
        for (final (i, p) in Ledger.I.pays.take(12).indexed)
          {
            'n': p.name,
            if (p.value.isNotEmpty) 'v': p.value,
            if (p.url.isNotEmpty) 'u': p.url,
            'co': p.color,
            // the bank's picture if the developer put one; and the shop's own picture (few, to keep the link light)
            if (Logos.I.b64Of(p.name) != null) 'lg': Logos.I.b64Of(p.name),
            if (p.img.isNotEmpty && p.img.length < 90000 && i < 5) 'q': p.img,
          }
      ],
      'more': es.length - rows.length,
      'rows': [
        for (final e in rows)
          {'i': e.id, 'd': e.date, 'a': e.signed, 'c': curName(e.cur), if (e.note.isNotEmpty) 't': e.note.length > 120 ? e.note.substring(0, 120) : e.note}
      ],
    };
  }

  static String _newId() {
    const abc = 'abcdefghijkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(22, (_) => abc[r.nextInt(abc.length)]).join();
  }

  /// Makes the link (one write) and gives its address; null when he is not signed in or it failed.
  Future<String?> create(Account a, {String kind = 'c', String amount = ''}) async {
    final u = _uid;
    if (u.isEmpty) return null;
    final id = _newId();
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      await _col.doc(id).set({
        'o': u,
        'k': kind,
        's': 0,
        'at': now,
        'shop': shop(),
        'n': a.name,
        'lg': Ledger.I.lang,
        if (trusted) 'tm': true,
        // his bell is off: the server tells nobody when he answers
        if (!rings(a.id)) 'nb': true,
        if (amount.isNotEmpty) 'am': amount,
        ..._snapshot(a),
      }).timeout(const Duration(seconds: 15));
    } catch (_) {
      return null;
    }
    items.add(Link(id: id, acc: a.id, kind: kind, at: now, amount: amount));
    if (kind == 'c') _sig[id] = _sigOf(a);
    History.add(kind == 'c' ? 'lsent' : 'lpay', a.id, text: kind == 'c' ? balanceLine(a) : amount);
    await _save();
    notifyListeners();
    watch();
    unawaited(Push.I.start(ask: true));
    return '$page?i=$id';
  }

  // ───────── the links follow the book, at most once an hour

  final Map<String, String> _sig = {};
  Timer? _hour;
  static String _sigOf(Account a) => '${Ledger.I.countOf(a.id)}|${Ledger.I.lastMove(a.id)}|${balanceLine(a)}';

  /// The latest agreement link of each account is written again when the account's lines changed
  /// since it was last written: so a customer who kept the link sees the new lines within the hour.
  /// Nothing is written for an account that did not change.
  Future<void> sync() async {
    if (_uid.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final seen = <String>{};
    var wrote = false;
    for (final l in items.reversed.toList()) {
      if (l.kind != 'c' || !seen.add(l.acc) || now - l.at > 120 * 86400000) continue;
      final a = Ledger.I.account(l.acc);
      if (a == null) continue;
      final g = _sigOf(a);
      if (_sig[l.id] == g) continue;
      try {
        await _col.doc(l.id).update({..._snapshot(a), 'up': now}).timeout(const Duration(seconds: 15));
        _sig[l.id] = g;
        wrote = true;
      } catch (_) {}
    }
    if (wrote) {
      try {
        await (await SharedPreferences.getInstance()).setString('links_sig', jsonEncode(_sig));
      } catch (_) {}
    }
  }

  /// What reached the signed-in person as a customer, from every shop: newest first.
  Future<List<Map<String, dynamic>>> mine() async {
    final u = _uid;
    if (u.isEmpty) return [];
    final q = await _col.where('cu', isEqualTo: u).limit(60).get().timeout(const Duration(seconds: 20));
    final out = [
      for (final d in q.docs) {...d.data(), 'id': d.id}
    ];
    out.sort((a, b) => ((b['at'] as num?) ?? 0).compareTo((a['at'] as num?) ?? 0));
    return out;
  }

  /// Listens for answers only while something waits; each answer is one read.
  void watch() {
    final u = _uid;
    final need = u.isNotEmpty && items.any((l) => l.waiting);
    if (!need) {
      _sub?.cancel();
      _sub = null;
      _subUid = '';
      return;
    }
    if (_sub != null && _subUid == u) return;
    _sub?.cancel();
    _subUid = u;
    try {
      _sub = _col.where('o', isEqualTo: u).where('s', isEqualTo: 1).snapshots().listen((q) {
        for (final d in q.docs) {
          _take(d.id, d.data());
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  Future<void> _take(String id, Map<String, dynamic> m) async {
    final i = items.indexWhere((l) => l.id == id);
    if (i < 0) {
      // made on another phone of his: nothing here to tie it to
      return;
    }
    final l = items[i];
    final r = m['r'];
    if (l.state == 1 || r is! Map) return;
    final a = Ledger.I.account(l.acc);
    l.state = 1;
    l.repliedAt = (r['at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
    l.note = '${r['note'] ?? ''}';
    final name = a?.name ?? '';
    if (l.kind == 'p' && r['paid'] == true) {
      // paid straight to the shop through the pay-now link: written by itself, no picture to look at
      l.amount = '${r['amt'] ?? l.amount}';
      final v = (r['n'] as num?)?.toDouble() ?? double.tryParse(RegExp(r'[0-9]+(\.[0-9]+)?').firstMatch(westDigits(l.amount).replaceAll(',', ''))?.group(0) ?? '');
      if (a != null && v != null && v > 0) {
        Ledger.I.addEntry(acc: a.id, amount: v, dir: kIOwe, cur: a.cur, note: tr('سداد مباشر من الرابط'));
        l.decided = 'y';
        History.add('lpaid', l.acc, text: l.amount);
        if (rings(l.acc)) said.value = tr('سدّد {0} {1}', [name, l.amount]);
      }
      unawaited(_col.doc(id).update({'s': 2, 'pd': 'y'}).catchError((_) {}));
    } else if (l.kind == 'p') {
      final img = '${r['img'] ?? ''}';
      l.amount = '${r['amt'] ?? l.amount}';
      if (img.isNotEmpty) {
        l.photo = true;
        try {
          await (await SharedPreferences.getInstance()).setString('lp_$id', img);
        } catch (_) {}
      }
      History.add('lpic', l.acc, text: l.amount);
      if (rings(l.acc)) said.value = tr('{0} أرسل صورة سداد {1}', [name, l.amount]);
      // the picture stays on this phone only
      unawaited(_col.doc(id).update({'s': 2, 'r.img': FieldValue.delete(), 'r.got': true}).catchError((_) {}));
    } else {
      final marks = r['m'];
      if (marks is Map) l.marks = {for (final e in marks.entries) '${e.key}': '${e.value}' == 'y' ? 'y' : 'n'};
      final notes = r['x'];
      if (notes is Map) l.notes = {for (final e in notes.entries) '${e.key}': '${e.value}'};
      if (l.agreedAll && a != null) {
        a.confirmedAt = l.repliedAt;
        a.confirmedText = balanceLine(a);
        agreed.add(a.id);
        History.add('lyes', a.id, text: a.confirmedText!);
        Ledger.I.touch();
        if (rings(l.acc)) said.value = tr('أقرّ {0} برصيده', [name]);
      } else {
        final first = l.objected.isEmpty ? null : _line(l.objected.first);
        History.add('lno', l.acc, text: [for (final x in l.objected) _lineText(_line(x))].join(tr('، ')));
        if (rings(l.acc)) said.value = first == null ? tr('اعترض {0} على رصيده', [name]) : tr('اعترض {0} على قيد: {1}', [name, _lineText(first)]);
      }
      unawaited(_col.doc(id).update({'s': 2}).catchError((_) {}));
    }
    await _save();
    notifyListeners();
    watch();
  }

  Entry? _line(String id) {
    for (final e in Ledger.I.entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  Entry? line(String id) => _line(id);

  static String _lineText(Entry? e) => e == null ? tr('قيد محذوف') : '${e.note.isEmpty ? (e.dir > 0 ? tr('عنده لي') : tr('عندي له')) : e.note}، ${money(e.amount)} ${curName(e.cur)}';
  String lineText(String id) => _lineText(_line(id));

  /// The shop answers an objection: 'fixed' (the line was put right) or 'right' (the line stands), with
  /// a word. The customer sees it under his objection, and the lines as they are now.
  Future<bool> answer(Link l, String entry, String kind, String text) async {
    l.answers[entry] = {'k': kind, 't': text, 'at': DateTime.now().millisecondsSinceEpoch};
    final a = Ledger.I.account(l.acc);
    History.add(kind == 'fixed' ? 'lfix' : 'lright', l.acc, text: text.isEmpty ? _lineText(_line(entry)) : '${_lineText(_line(entry))}: $text');
    await _save();
    notifyListeners();
    try {
      await _col.doc(l.id).update({
        'w.$entry': l.answers[entry],
        if (a != null) ..._snapshot(a),
      }).timeout(const Duration(seconds: 15));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The picture of payment kept on this phone, or null.
  Future<Uint8List?> picture(Link l) async {
    try {
      final s = (await SharedPreferences.getInstance()).getString('lp_${l.id}');
      if (s == null || s.isEmpty) return null;
      return base64Decode(s.contains(',') ? s.substring(s.indexOf(',') + 1) : s);
    } catch (_) {
      return null;
    }
  }

  /// The shop's yes or no to a payment picture; with a yes the payment is written by the caller.
  Future<void> decide(Link l, bool yes, {String why = ''}) async {
    l.decided = yes ? 'y' : 'n';
    History.add(yes ? 'lpaid' : 'lrej', l.acc, text: why.isEmpty ? l.amount : '${l.amount}: $why');
    await _save();
    notifyListeners();
    try {
      await _col.doc(l.id).update({'pd': l.decided, if (why.isNotEmpty) 'pw': why});
    } catch (_) {}
  }

  /// A link not answered is called back: it stops working for him.
  Future<void> cancel(Link l) async {
    items.remove(l);
    await _save();
    notifyListeners();
    watch();
    try {
      await _col.doc(l.id).delete();
    } catch (_) {}
  }
}
