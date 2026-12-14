import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'account.dart' as me;
import 'cloud.dart';
import 'perks.dart';

/// One worker of the owner's shop: what he may do, and whether he joined yet.
class Worker {
  final String code;
  String name;
  bool edit, del;
  String uid, joinedAs;
  Worker({required this.code, required this.name, this.edit = false, this.del = false, this.uid = '', this.joinedAs = ''});
  bool get joined => uid.isNotEmpty;
  Map<String, dynamic> toJson() => {'c': code, 'n': name, 'e': edit, 'd': del, 'w': uid, 'wn': joinedAs};
  factory Worker.fromJson(Map<String, dynamic> j) =>
      Worker(code: '${j['c']}', name: '${j['n'] ?? ''}', edit: j['e'] == true, del: j['d'] == true, uid: '${j['w'] ?? ''}', joinedAs: '${j['wn'] ?? ''}');
}

/// A shop he works in, on the worker's phone.
class Joined {
  final String code, owner;
  String shop, name;
  bool edit, del;
  Joined({required this.code, required this.owner, this.shop = '', this.name = '', this.edit = false, this.del = false});
  Map<String, dynamic> toJson() => {'c': code, 'o': owner, 's': shop, 'n': name, 'e': edit, 'd': del};
  factory Joined.fromJson(Map<String, dynamic> j) =>
      Joined(code: '${j['c']}', owner: '${j['o']}', shop: '${j['s'] ?? ''}', name: '${j['n'] ?? ''}', edit: j['e'] == true, del: j['d'] == true);
}

/// The shop's book as the worker sees it: its customers and their lines, with what he wrote and
/// the owner's phone has not taken in yet.
class ShopBook {
  final List<Account> accounts = [];
  final List<Entry> entries = [];
  List<String> currencies = ['دولار'];
  String defaultCur = 'دولار';
  int at = 0;

  /// The marks of the lines and customers still waiting for the owner's phone.
  final Set<String> waiting = {};

  Map<String, double> balances(String acc) {
    final m = <String, double>{};
    for (final e in entries.where((e) => e.acc == acc)) {
      m[e.cur] = (m[e.cur] ?? 0) + e.signed;
    }
    m.removeWhere((_, v) => v.abs() < 0.005);
    return m;
  }

  List<Entry> linesOf(String acc) => entries.where((e) => e.acc == acc).toList()..sort((a, b) => b.date.compareTo(a.date));

  /// One step of a worker, laid over the book (the same way the owner's phone will take it in).
  void lay(Map<String, dynamic> op) {
    try {
      switch ('${op['k']}') {
        case 'acc':
          final a = Map<String, dynamic>.from(op['a'] as Map);
          if (!accounts.any((x) => x.id == a['id'])) {
            accounts.add(Account(id: '${a['id']}', name: '${a['name']}', groupId: 'g0', cur: defaultCur, phone: '${a['phone'] ?? ''}', created: 0));
            waiting.add('${a['id']}');
          }
        case 'add':
          final e = Entry.fromJson(Map<String, dynamic>.from(op['e'] as Map));
          if (!entries.any((x) => x.id == e.id)) {
            entries.add(e);
            waiting.add(e.id);
          }
        case 'edit':
          final e = Entry.fromJson(Map<String, dynamic>.from(op['e'] as Map));
          final i = entries.indexWhere((x) => x.id == e.id);
          if (i >= 0) {
            entries[i]
              ..amount = e.amount
              ..dir = e.dir
              ..cur = e.cur
              ..note = e.note
              ..date = e.date;
            waiting.add(e.id);
          }
        case 'del':
          final id = '${(op['e'] as Map)['id']}';
          entries.removeWhere((x) => x.id == id);
      }
    } catch (_) {}
  }
}

/// «عمال المحل»: the owner lets workers write in his shop's book from their own phones. Each
/// worker joins with a short code; what he writes goes to the owner's book as a step the owner's
/// phone takes in (checking what that worker may do) and records under the worker's name.
/// Reads and writes stay few: a worker's step is one write; the owner's phone asks for the steps
/// only when he has workers, and the worker reads the book once each time he opens the shop.
class Staff extends ChangeNotifier with WidgetsBindingObserver {
  Staff._();
  static final Staff I = Staff._();

  final List<Worker> workers = [];
  final List<Joined> shops = [];
  bool busy = false;

  /// For the pictures: made-up workers, and nothing asked of the servers.
  bool demo = false;
  int _lastInbox = 0;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  String? get _uid => demo ? 'demo' : FirebaseAuth.instance.currentUser?.uid;
  CollectionReference<Map<String, dynamic>> get _invites => _db.collection('staff');

  Future<void> init() async {
    try {
      final p = await SharedPreferences.getInstance();
      workers
        ..clear()
        ..addAll((jsonDecode(p.getString('st_workers') ?? '[]') as List).map((e) => Worker.fromJson(Map<String, dynamic>.from(e as Map))));
      shops
        ..clear()
        ..addAll((jsonDecode(p.getString('st_shops') ?? '[]') as List).map((e) => Joined.fromJson(Map<String, dynamic>.from(e as Map))));
    } catch (_) {}
    WidgetsBinding.instance.addObserver(this);
    unawaited(inbox());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) unawaited(inbox());
  }

  Future<void> _keep() async {
    notifyListeners();
    if (demo) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('st_workers', jsonEncode([for (final w in workers) w.toJson()]));
      await p.setString('st_shops', jsonEncode([for (final s in shops) s.toJson()]));
    } catch (_) {}
  }

  static String _newCode() {
    const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return [for (var i = 0; i < 8; i++) abc[r.nextInt(abc.length)]].join();
  }

  String get _shopName {
    final s = Perks.I.shopName.trim();
    return s.isNotEmpty ? s : me.Account.I.name;
  }

  // ───────────── the owner's side ─────────────

  /// A new worker: his name and what he may do. Gives back his code, or null when it failed.
  Future<Worker?> invite(String name, {required bool edit, required bool del}) async {
    final uid = _uid;
    if (uid == null) return null;
    final w = Worker(code: _newCode(), name: name.trim(), edit: edit, del: del);
    try {
      if (!demo) {
        await _invites.doc(w.code).set({'o': uid, 'on': me.Account.I.name, 'sh': _shopName, 'n': w.name, 'e': edit, 'd': del, 'w': '', 'ct': DateTime.now().millisecondsSinceEpoch}).timeout(const Duration(seconds: 20));
      }
      workers.add(w);
      await _keep();
      return w;
    } catch (_) {
      return null;
    }
  }

  /// Who joined since the last look (one read for each worker).
  Future<bool> refreshWorkers() async {
    final uid = _uid;
    if (uid == null || demo) return false;
    try {
      final q = await _invites.where('o', isEqualTo: uid).get().timeout(const Duration(seconds: 20));
      final seen = <String>{};
      for (final d in q.docs) {
        final j = d.data();
        seen.add(d.id);
        final i = workers.indexWhere((w) => w.code == d.id);
        final w = i >= 0 ? workers[i] : Worker(code: d.id, name: '${j['n'] ?? ''}');
        w
          ..name = '${j['n'] ?? w.name}'
          ..edit = j['e'] == true
          ..del = j['d'] == true
          ..uid = '${j['w'] ?? ''}'
          ..joinedAs = '${j['wn'] ?? ''}';
        if (i < 0) workers.add(w);
      }
      workers.removeWhere((w) => !seen.contains(w.code));
      await _keep();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setCan(Worker w, {required bool edit, required bool del, String? name}) async {
    try {
      if (!demo) {
        await _invites.doc(w.code).update({'e': edit, 'd': del, if (name != null && name.trim().isNotEmpty) 'n': name.trim(), 'sh': _shopName}).timeout(const Duration(seconds: 20));
      }
      w
        ..edit = edit
        ..del = del;
      if (name != null && name.trim().isNotEmpty) w.name = name.trim();
      await _keep();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Stops a worker: from this moment he can neither see the book nor write in it.
  Future<bool> stop(Worker w) async {
    final uid = _uid;
    if (uid == null) return false;
    try {
      if (!demo) {
        final b = _db.batch();
        if (w.joined) b.delete(_db.collection('books').doc(uid).collection('staff').doc(w.uid));
        b.delete(_invites.doc(w.code));
        await b.commit().timeout(const Duration(seconds: 20));
      }
      workers.removeWhere((x) => x.code == w.code);
      await _keep();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Takes in what the workers wrote: each step is checked against what its worker may do,
  /// written in the book under his name, then removed from the waiting list. Returns how many.
  Future<int> inbox({bool force = false}) async {
    final uid = _uid;
    if (uid == null || demo || workers.isEmpty) return 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - _lastInbox < 120000) return 0;
    _lastInbox = now;
    try {
      final col = _db.collection('books').doc(uid).collection('ops');
      final q = await col.get().timeout(const Duration(seconds: 20));
      if (q.docs.isEmpty) return 0;
      final docs = q.docs.toList()..sort((a, b) => ((a.data()['ct'] as num?) ?? 0).compareTo((b.data()['ct'] as num?) ?? 0));
      if (docs.any((d) => !workers.any((w) => w.code == d.data()['c'] && w.joined))) await refreshWorkers();
      final l = Ledger.I;
      var n = 0;
      for (final d in docs) {
        final op = d.data();
        final i = workers.indexWhere((w) => w.code == op['c'] && w.uid == op['w']);
        if (i < 0) continue; // not one of his workers: left out, and removed below
        final w = workers[i];
        History.by = w.name;
        try {
          var ok = false;
          var acc = '';
          switch ('${op['k']}') {
            case 'acc':
              final a = Map<String, dynamic>.from(op['a'] as Map);
              acc = '${a['id']}';
              ok = l.putAccount(acc, '${a['name'] ?? ''}', '${a['phone'] ?? ''}');
            case 'add':
              final e = Entry.fromJson(Map<String, dynamic>.from(op['e'] as Map));
              acc = e.acc;
              ok = l.putEntry(e);
            case 'edit':
              final j = Map<String, dynamic>.from(op['e'] as Map);
              acc = '${j['a']}';
              ok = w.edit && l.changeEntry(j);
              if (!w.edit) History.add('refused', acc, text: tr('حاول تعديل قيد وليس له ذلك'));
            case 'del':
              final j = Map<String, dynamic>.from(op['e'] as Map);
              acc = '${j['a']}';
              final x = l.entries.where((x) => x.id == j['id']).toList();
              if (!w.del) {
                History.add('refused', acc, text: tr('حاول حذف قيد وليس له ذلك'));
              } else if (x.isNotEmpty) {
                l.deleteEntry(x.first);
                ok = true;
              }
          }
          if (ok) n++;
        } catch (_) {
        } finally {
          History.by = null;
        }
      }
      // the book goes up first, so the worker finds his lines in it when they leave the waiting list
      await Cloud.I.push();
      final b = _db.batch();
      for (final d in docs) {
        b.delete(d.reference);
      }
      await b.commit().timeout(const Duration(seconds: 20));
      if (n > 0) notifyListeners();
      return n;
    } catch (_) {
      return 0;
    } finally {
      History.by = null;
    }
  }

  // ───────────── the worker's side ─────────────

  /// Joins a shop with the code its owner sent. Gives back a word when it failed, null when done.
  Future<String?> join(String raw) async {
    final uid = _uid;
    if (uid == null) return tr('ادخل بحسابك أولًا');
    final code = RegExp(r'[A-Z2-9]{8}').firstMatch(raw.toUpperCase().replaceAll(RegExp(r'[\s\-]'), ''))?.group(0) ?? '';
    if (code.isEmpty) return tr('الرمز ثمانية أحرف وأرقام، كما أرسله صاحب المحل');
    if (shops.any((s) => s.code == code)) return null;
    try {
      final d = await _invites.doc(code).get().timeout(const Duration(seconds: 20));
      final j = d.data();
      if (j == null) return tr('لم نجد هذا الرمز. تأكد منه، أو اطلب رمزًا جديدًا');
      if (j['o'] == uid) return tr('هذا رمز محلّك أنت. أرسله إلى العامل');
      final taken = '${j['w'] ?? ''}';
      if (taken.isNotEmpty && taken != uid) return tr('هذا الرمز استعمله عامل آخر. اطلب رمزًا جديدًا');
      if (taken.isEmpty) {
        final b = _db.batch();
        b.update(_invites.doc(code), {'w': uid, 'wn': me.Account.I.name, 'wt': DateTime.now().millisecondsSinceEpoch});
        b.set(_db.collection('books').doc('${j['o']}').collection('staff').doc(uid), {'c': code});
        await b.commit().timeout(const Duration(seconds: 20));
      }
      shops.add(Joined(code: code, owner: '${j['o']}', shop: '${j['sh'] ?? j['on'] ?? ''}', name: '${j['n'] ?? ''}', edit: j['e'] == true, del: j['d'] == true));
      await _keep();
      return null;
    } catch (_) {
      return tr('تعذّر الانضمام. تأكد من الإنترنت وحاول ثانية');
    }
  }

  Future<void> leave(Joined s) async {
    final uid = _uid;
    try {
      if (uid != null && !demo) await _db.collection('books').doc(s.owner).collection('staff').doc(uid).delete().timeout(const Duration(seconds: 15));
    } catch (_) {}
    shops.removeWhere((x) => x.code == s.code);
    await _keep();
  }

  /// Opens the shop: what he may do now, the book as the owner's phone last kept it, and over it
  /// his own steps still waiting. Null when it could not be read; [gone] when he was stopped.
  bool gone = false;
  Future<ShopBook?> open(Joined s) async {
    gone = false;
    final uid = _uid;
    if (uid == null) return null;
    if (demo) {
      final b = _parse(Ledger.I.toJson());
      return b;
    }
    try {
      final inv = (await _invites.doc(s.code).get().timeout(const Duration(seconds: 20))).data();
      if (inv == null || inv['w'] != uid) {
        gone = true;
        shops.removeWhere((x) => x.code == s.code);
        await _keep();
        return null;
      }
      s
        ..shop = '${inv['sh'] ?? s.shop}'
        ..name = '${inv['n'] ?? s.name}'
        ..edit = inv['e'] == true
        ..del = inv['d'] == true;
      unawaited(_keep());
      final book = _db.collection('books').doc(s.owner);
      final head = (await book.get().timeout(const Duration(seconds: 25))).data();
      var b = ShopBook();
      if (head != null) {
        final n = (head['parts'] as num?)?.toInt() ?? 0;
        final sb = StringBuffer();
        if (n == 0) {
          sb.write('${head['d'] ?? ''}');
        } else {
          for (var i = 0; i < n; i++) {
            sb.write('${(await book.collection('parts').doc('p$i').get()).data()?['d'] ?? ''}');
          }
        }
        if (sb.isNotEmpty) {
          b = _parse(jsonDecode(utf8.decode(GZipDecoder().decodeBytes(base64Decode(sb.toString())))) as Map<String, dynamic>);
        }
      }
      final mine = await book.collection('ops').where('w', isEqualTo: uid).get().timeout(const Duration(seconds: 20));
      final ops = [for (final d in mine.docs) d.data()]..sort((a, b) => ((a['ct'] as num?) ?? 0).compareTo((b['ct'] as num?) ?? 0));
      for (final op in ops) {
        b.lay(op);
      }
      return b;
    } catch (_) {
      return null;
    }
  }

  ShopBook _parse(Map<String, dynamic> j) {
    final b = ShopBook();
    b.at = (j['at'] as num?)?.toInt() ?? 0;
    for (final a in (j['accounts'] ?? const []) as List) {
      final x = Account.fromJson(Map<String, dynamic>.from(a as Map));
      if (!x.archived) b.accounts.add(x);
    }
    for (final e in (j['entries'] ?? const []) as List) {
      b.entries.add(Entry.fromJson(Map<String, dynamic>.from(e as Map)));
    }
    final c = [for (final x in (j['currencies'] ?? const []) as List) '$x'];
    if (c.isNotEmpty) b.currencies = c;
    b.defaultCur = '${j['defaultCur'] ?? b.currencies.first}';
    return b;
  }

  /// One step of the worker goes to the owner's book (one write), and shows at once on his own view.
  Future<bool> send(Joined s, ShopBook b, Map<String, dynamic> op) async {
    final uid = _uid;
    if (uid == null) return false;
    final full = {...op, 'w': uid, 'c': s.code, 'ct': DateTime.now().millisecondsSinceEpoch};
    try {
      if (!demo) {
        await _db.collection('books').doc(s.owner).collection('ops').add({...full, 't': FieldValue.serverTimestamp()}).timeout(const Duration(seconds: 20));
      }
      b.lay(full);
      return true;
    } catch (_) {
      return false;
    }
  }
}
