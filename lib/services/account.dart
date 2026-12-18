import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr.dart';
import 'cloud.dart';
import 'plus.dart';

/// The owner's account (Firebase project «smart-ledger-2635a»): he signs in with Google or Apple
/// before the book opens, writes his name once, and is given a number of seven digits in the order
/// of joining, from 1000001. Nobody can look anyone up: a person's record is read by himself alone
/// (and by the developer, who sees only how many have joined).
/// The book itself stays on the phone; the account holds his name and number only.
class Account extends ChangeNotifier {
  Account._();
  static final Account I = Account._();

  static const devEmail = 'www774475437@gmail.com';
  static const _key = 'AIzaSyDPCNezAS0-lniQvxzYbSphMKDwQ1wn7aY';
  static const _sender = '99904779770';
  static const _project = 'smart-ledger-2635a';
  static const _bucket = 'smart-ledger-2635a.firebasestorage.app';
  static const _iosClient = '99904779770-ne47kim2l8hklo3f4v2l0p5enejf7fvi.apps.googleusercontent.com';
  static const _webClient = '99904779770-6gn7ot57ev0j4l4dhd4migj5djlm31ca.apps.googleusercontent.com';
  static const _web = FirebaseOptions(
      apiKey: _key,
      appId: '1:99904779770:web:f6bf4e2e1fe9a214be6043',
      messagingSenderId: _sender,
      projectId: _project,
      authDomain: 'smart-ledger-2635a.firebaseapp.com',
      storageBucket: _bucket);
  static const _android =
      FirebaseOptions(apiKey: _key, appId: '1:99904779770:android:11f93db033123759be6043', messagingSenderId: _sender, projectId: _project, storageBucket: _bucket);
  static const _ios = FirebaseOptions(
      apiKey: _key,
      appId: '1:99904779770:ios:f3f84d6ee1a6f032be6043',
      messagingSenderId: _sender,
      projectId: _project,
      storageBucket: _bucket,
      iosBundleId: 'com.abualathari.smartLedger',
      iosClientId: _iosClient);

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get onApple => !kIsWeb && Platform.isIOS;

  /// Where the account is asked for: the phones and the website. On the computers the book opens as before.
  static bool get needed => kIsWeb || Platform.isAndroid || Platform.isIOS;

  /// Apple's button is shown on the iPhone and on the website.
  static bool get appleOffered => kIsWeb || onApple;

  bool started = false, ready = false, busy = false;
  User? user;
  String name = '';
  int number = 0;
  String _uid = '';

  bool get signedIn => user != null;

  /// Signed in and registered: his name and number are known (kept on the phone too, so the book
  /// opens without the internet).
  bool get complete => user != null && _uid == user!.uid && number > 0 && name.isNotEmpty;
  bool get isDev => (user?.email ?? '') == devEmail;
  String get email => user?.email ?? '';

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  Future<void>? _starting;

  Future<void> init() => _starting ??= _init();

  Future<void> _init() async {
    final p = await SharedPreferences.getInstance();
    _uid = p.getString('acc_uid') ?? '';
    name = p.getString('acc_name') ?? '';
    number = p.getInt('acc_num') ?? 0;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: kIsWeb ? _web : (onApple ? _ios : _android));
      // the proof that a request comes from this app itself (the helper's server asks for it)
      if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
        try {
          await FirebaseAppCheck.instance.activate(
              providerAndroid: const AndroidPlayIntegrityProvider(), providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider());
        } catch (e) {
          debugPrint('app check: $e');
        }
      }
      ready = true;
      user = FirebaseAuth.instance.currentUser;
      FirebaseAuth.instance.authStateChanges().listen(_onUser);
    } catch (_) {
      ready = false;
    }
    started = true;
    notifyListeners();
    if (user != null) unawaited(_profile());
  }

  Future<void> _onUser(User? u) async {
    final changed = u?.uid != user?.uid;
    user = u;
    notifyListeners();
    if (u != null && changed) await _profile();
  }

  Future<void> _keep() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('acc_uid', _uid);
    await p.setString('acc_name', name);
    await p.setInt('acc_num', number);
  }

  /// Reads his record; when it is new on this phone, his name and number come from it.
  Future<void> _profile() async {
    final u = user;
    if (u == null) return;
    try {
      final d = await _db.collection('users').doc(u.uid).get();
      final m = d.data();
      if (m != null && (m['num'] as num?) != null) {
        _uid = u.uid;
        name = '${m['name'] ?? ''}';
        number = (m['num'] as num).toInt();
        await _keep();
      } else if (_uid != u.uid) {
        // another account than the one kept here, and not registered yet
        _uid = u.uid;
        name = '';
        number = 0;
        await _keep();
      }
    } catch (_) {}
    notifyListeners();
    unawaited(Plus.I.refresh());
    // his book kept in his account: brought down on a new phone, kept up after each change
    if (complete) unawaited(Cloud.I.afterSignIn());
  }

  /// Returns a reason when it did not work, or null when he is in.
  Future<String?> signInGoogle() async {
    await init();
    if (!ready) return tr('تعذّر الاتصال. تحقّق من الإنترنت ثم أعد المحاولة.');
    busy = true;
    notifyListeners();
    try {
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}));
      } else {
        final g = GoogleSignIn(clientId: onApple ? _iosClient : null, serverClientId: _webClient, scopes: const ['email']);
        try {
          await g.signOut();
        } catch (_) {}
        final acc = await g.signIn();
        if (acc == null) return '';
        final a = await acc.authentication;
        await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: a.idToken, accessToken: a.accessToken));
      }
      user = FirebaseAuth.instance.currentUser;
      await _profile();
      return user == null ? tr('لم يكتمل الدخول. أعد المحاولة.') : null;
    } catch (e) {
      return _why(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<String?> signInApple() async {
    await init();
    if (!ready) return tr('تعذّر الاتصال. تحقّق من الإنترنت ثم أعد المحاولة.');
    busy = true;
    notifyListeners();
    try {
      final pr = AppleAuthProvider()
        ..addScope('email')
        ..addScope('name');
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(pr);
      } else {
        await FirebaseAuth.instance.signInWithProvider(pr);
      }
      user = FirebaseAuth.instance.currentUser;
      await _profile();
      return user == null ? tr('لم يكتمل الدخول. أعد المحاولة.') : null;
    } catch (e) {
      return _why(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  String _why(Object e) {
    final s = '$e';
    if (s.contains('cancel') || s.contains('popup-closed') || s.contains('1001')) return '';
    if (s.contains('network')) return tr('تعذّر الاتصال. تحقّق من الإنترنت ثم أعد المحاولة.');
    return tr('تعذّر الدخول. أعد المحاولة بعد قليل.');
  }

  /// Writes his name and gives him the next number, both at once, so no two people get the same one.
  Future<String?> register(String n) async {
    final u = user;
    final nm = n.trim();
    if (u == null) return tr('سجّل الدخول أولًا.');
    if (nm.length < 2) return tr('اكتب اسمك.');
    if (nm.length > 40) return tr('الاسم طويل. اختصره.');
    busy = true;
    notifyListeners();
    try {
      final me = _db.collection('users').doc(u.uid);
      final counter = _db.collection('meta').doc('counter');
      final got = await _db.runTransaction<int>((tx) async {
        final mine = await tx.get(me);
        final had = (mine.data()?['num'] as num?)?.toInt();
        if (had != null) {
          tx.update(me, {'name': nm});
          return had;
        }
        final c = await tx.get(counter);
        final next = c.exists ? ((c.data()?['next'] as num?)?.toInt() ?? 1000001) : 1000001;
        tx.set(me, {'name': nm, 'num': next, 'at': FieldValue.serverTimestamp(), 'via': onApple ? 'ios' : (_isAndroid ? 'android' : 'web')});
        tx.set(counter, {'next': next + 1});
        return next;
      });
      _uid = u.uid;
      name = nm;
      number = got;
      await _keep();
      return null;
    } catch (e) {
      return '$e'.contains('unavailable') || '$e'.contains('network')
          ? tr('تعذّر الاتصال. تحقّق من الإنترنت ثم أعد المحاولة.')
          : tr('تعذّر الحفظ. أعد المحاولة بعد قليل.');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Changes his name (the number stays his).
  Future<String?> rename(String n) async {
    final u = user;
    final nm = n.trim();
    if (u == null || number == 0) return tr('سجّل الدخول أولًا.');
    if (nm.length < 2) return tr('اكتب اسمك.');
    if (nm.length > 40) return tr('الاسم طويل. اختصره.');
    try {
      await _db.collection('users').doc(u.uid).update({'name': nm});
      name = nm;
      await _keep();
      notifyListeners();
      return null;
    } catch (_) {
      return tr('تعذّر الحفظ. أعد المحاولة بعد قليل.');
    }
  }

  /// For the developer: how many have joined.
  Future<int?> joined() async {
    try {
      final c = await _db.collection('meta').doc('counter').get();
      final next = (c.data()?['next'] as num?)?.toInt();
      return next == null ? 0 : next - 1000001;
    } catch (_) {
      return null;
    }
  }

  /// Deletes his account for good: his record and request in Firebase, then the sign-in itself.
  /// Returns a reason when it did not work, or null when done. The book on the phone stays.
  Future<String?> deleteForever() async {
    final u = user;
    if (u == null) return tr('سجّل الدخول أولًا.');
    busy = true;
    notifyListeners();
    try {
      try {
        await _db.collection('requests').doc(u.uid).delete();
      } catch (_) {}
      await Cloud.I.removeAll();
      await _db.collection('users').doc(u.uid).delete();
      try {
        await u.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'requires-recent-login') {
          // asked to sign in again, then deleted
          final again = (u.providerData.any((p) => p.providerId == 'apple.com')) ? await signInApple() : await signInGoogle();
          if (again != null && again.isNotEmpty) return again;
          await FirebaseAuth.instance.currentUser?.delete();
        } else {
          rethrow;
        }
      }
      await signOut();
      return null;
    } catch (_) {
      return tr('تعذّر حذف الحساب. أعد المحاولة بعد قليل.');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (!kIsWeb) await GoogleSignIn().signOut();
    } catch (_) {}
    user = null;
    _uid = '';
    name = '';
    number = 0;
    await _keep();
    notifyListeners();
  }
}
