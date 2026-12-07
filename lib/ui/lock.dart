import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'kit.dart';

/// The fingerprint (or face) lock of the book.
class Lock {
  static final _auth = LocalAuthentication();

  static Future<bool> available() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> ask() async {
    try {
      return await _auth.authenticate(
        localizedReason: tr('افتح دفتر الحسابات'),
        options: const AuthenticationOptions(stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }
}

/// Covers the book until the owner opens it with his fingerprint or face, at start and after
/// the app has been away for more than a minute.
class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool _locked = Ledger.I.lockOn;
  DateTime? _away;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (!Ledger.I.lockOn) return;
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      _away ??= DateTime.now();
    } else if (s == AppLifecycleState.resumed) {
      final a = _away;
      _away = null;
      if (a != null && DateTime.now().difference(a).inSeconds > 60 && !_locked) {
        setState(() => _locked = true);
        _open();
      }
    }
  }

  Future<void> _open() async {
    if (_asking) return;
    _asking = true;
    final ok = await Lock.ask();
    _asking = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    return Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/images/icon.png', width: 110, height: 110)),
          SizedBox(height: 22),
          Text(tr('دفتر الحسابات مقفل'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          SizedBox(height: 24),
          SizedBox(width: 230, child: SoftButton(label: tr('افتح بالبصمة'), icon: Icons.fingerprint_rounded, onTap: _open)),
        ]),
      ),
    );
  }
}
