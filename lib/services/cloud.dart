import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';
import 'export.dart';

/// The book kept in his own account («books/{his id}»), by itself after each change: when he
/// changes his phone or removes the app, he signs in and finds it as it was. Only he can read it
/// (the rules of the database), not the developer nor anyone else.
/// To spend few reads and writes: the changes wait five minutes and go up together in one write
/// (or at once when he leaves the app); the book goes packed (gzip) in its one document (in parts
/// only when it passes a megabyte), so a new phone reads it in one go; each receipt picture apart.
class Cloud extends ChangeNotifier with WidgetsBindingObserver {
  Cloud._();
  static final Cloud I = Cloud._();

  static const _part = 700 * 1024;
  bool busy = false;
  int last = 0; // when it was last kept
  String _sig = '';
  Timer? _t;
  bool _started = false;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;
  DocumentReference<Map<String, dynamic>>? get _book => _uid == null ? null : _db.collection('books').doc(_uid);

  /// Listens to the book's saves, and brings the book down when this phone has none.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    final p = await SharedPreferences.getInstance();
    last = p.getInt('cl_last') ?? 0;
    _parts = p.getInt('cl_parts') ?? 0;
    WidgetsBinding.instance.addObserver(this);
    // the changes of five minutes go up together
    Ledger.onSaved = () {
      _due = true;
      _t ??= Timer(const Duration(minutes: 5), () {
        _t = null;
        push();
      });
    };
  }

  bool _due = false;
  int _parts = 0;

  /// Leaving the app: what waits goes up now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if ((s == AppLifecycleState.paused || s == AppLifecycleState.detached) && _due) {
      _t?.cancel();
      _t = null;
      push();
    }
  }

  /// After he signs in: when this phone's book is empty and his account keeps one, it comes back.
  Future<bool> afterSignIn() async {
    await start();
    final l = Ledger.I;
    final p = await SharedPreferences.getInstance();
    final mine = p.getString('cl_uid') ?? '';
    final uid = _uid ?? '';
    // an empty phone, or a book that was another account's: his own comes down when he has one
    final empty = l.entries.isEmpty && l.accounts.isEmpty;
    var came = false;
    if (empty || (mine.isNotEmpty && mine != uid)) came = await pull();
    await p.setString('cl_uid', uid);
    if (!came) unawaited(push());
    return came;
  }

  /// Keeps the book in his account now (when it changed since the last time).
  Future<void> push() async {
    final b = _book;
    if (b == null) return;
    try {
      final raw = utf8.encode(jsonEncode(Ledger.I.toJson()));
      final sig = '${raw.length}:${Object.hashAll(raw)}';
      if (sig == _sig) return;
      busy = true;
      notifyListeners();
      final packed = GZipEncoder().encode(raw);
      final text = base64Encode(packed);
      final batch = _db.batch();
      final head = <String, dynamic>{'at': FieldValue.serverTimestamp(), 'lines': Ledger.I.entries.length, 'people': Ledger.I.accounts.length};
      var n = 0;
      if (text.length <= _part) {
        head['d'] = text; // all of it in the one document: one write, one read
        head['parts'] = 0;
      } else {
        n = (text.length / _part).ceil();
        for (var i = 0; i < n; i++) {
          batch.set(b.collection('parts').doc('p$i'), {'d': text.substring(i * _part, ((i + 1) * _part).clamp(0, text.length))});
        }
        head['parts'] = n;
        head['d'] = FieldValue.delete();
      }
      for (var i = n; i < _parts; i++) {
        batch.delete(b.collection('parts').doc('p$i'));
      }
      batch.set(b, head, SetOptions(merge: true));
      // how much room his book takes (for the developer's count; the size only, never what is in it)
      final pics = (await Photos.all()).values.fold<int>(0, (t, v) => t + v.length);
      batch.update(_db.collection('users').doc(_uid), {'kb': ((text.length + pics) / 1024).round()});
      await batch.commit();
      _parts = n;
      _due = false;
      (await SharedPreferences.getInstance()).setInt('cl_parts', n);
      await _photos(b);
      _sig = sig;
      last = DateTime.now().millisecondsSinceEpoch;
      (await SharedPreferences.getInstance()).setInt('cl_last', last);
    } catch (_) {
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// The receipt pictures: those not kept yet go up, those removed go away.
  Future<void> _photos(DocumentReference<Map<String, dynamic>> b) async {
    final p = await SharedPreferences.getInstance();
    final sent = (p.getStringList('cl_ph') ?? const <String>[]).toSet();
    final now = await Photos.all();
    var changed = false;
    for (final e in now.entries) {
      if (sent.contains(e.key) || e.value.length > 900 * 1024) continue;
      await b.collection('photos').doc(e.key).set({'d': e.value});
      sent.add(e.key);
      changed = true;
    }
    for (final id in sent.difference(now.keys.toSet()).toList()) {
      await b.collection('photos').doc(id).delete();
      sent.remove(id);
      changed = true;
    }
    await p.setStringList('cl_ph', sent.toList());
    if (changed) await b.set({'photos': sent.length}, SetOptions(merge: true));
  }

  /// Brings his book down from his account (it replaces what is on the phone). True when it came.
  Future<bool> pull() async {
    final b = _book;
    if (b == null) return false;
    busy = true;
    notifyListeners();
    try {
      final head = (await b.get()).data();
      if (head == null) return false;
      final n = (head['parts'] as num?)?.toInt() ?? 0;
      final sb = StringBuffer();
      if (n == 0) {
        sb.write('${head['d'] ?? ''}');
      } else {
        for (var i = 0; i < n; i++) {
          sb.write('${(await b.collection('parts').doc('p$i').get()).data()?['d'] ?? ''}');
        }
      }
      if (sb.isEmpty) return false;
      _parts = n;
      final raw = utf8.decode(GZipDecoder().decodeBytes(base64Decode(sb.toString())));
      if (!Ledger.I.restore(raw, replace: true)) return false;
      // the pictures are read only when he has some
      if (((head['photos'] as num?) ?? 0) > 0) {
        final ph = await b.collection('photos').get();
        await Photos.restore({for (final d in ph.docs) d.id: d.data()['d']});
        (await SharedPreferences.getInstance()).setStringList('cl_ph', [for (final d in ph.docs) d.id]);
      }
      _sig = '';
      last = DateTime.now().millisecondsSinceEpoch;
      return true;
    } catch (_) {
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// When he deletes his account: his book goes from the servers too.
  Future<void> removeAll() async {
    final b = _book;
    if (b == null) return;
    try {
      for (final c in ['parts', 'photos']) {
        final q = await b.collection(c).get();
        for (final d in q.docs) {
          await d.reference.delete();
        }
      }
      await b.delete();
      final p = await SharedPreferences.getInstance();
      await p.remove('cl_ph');
    } catch (_) {}
  }
}
