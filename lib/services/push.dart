import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';

/// The notices that come while the book is closed (a customer answered a link, sent a payment
/// picture, or paid). The phone gives its address to his own record; the sending is done by the
/// server's part, which starts working the day it is switched on, with no new app.
class Push {
  Push._();
  static final Push I = Push._();
  bool _on = false;

  /// Asked for only once he has something to be told about (his first link).
  Future<void> start({bool ask = false}) async {
    if (kIsWeb) return;
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return;
      final sp = await SharedPreferences.getInstance();
      if (!ask && sp.getBool('push_asked') != true) return;
      final fm = FirebaseMessaging.instance;
      if (sp.getBool('push_asked') != true) {
        await sp.setBool('push_asked', true);
        await fm.requestPermission();
      }
      final t = await fm.getToken().timeout(const Duration(seconds: 20));
      if (t != null) await _keep(u.uid, t, sp);
      if (!_on) {
        _on = true;
        fm.onTokenRefresh.listen((n) async {
          final x = FirebaseAuth.instance.currentUser;
          if (x != null) await _keep(x.uid, n, await SharedPreferences.getInstance());
        });
      }
    } catch (_) {}
  }

  Future<void> _keep(String uid, String token, SharedPreferences sp) async {
    final sig = '$uid|$token|${Ledger.I.lang}|${Ledger.I.bells ? 1 : 0}';
    if (sp.getString('push_sig') == sig) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({'fcm': token, 'lg': Ledger.I.lang, 'bl': Ledger.I.bells}, SetOptions(merge: true));
      await sp.setString('push_sig', sig);
    } catch (_) {}
  }
}
