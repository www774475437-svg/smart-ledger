import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';

/// «الاشتراك»: the book is free in full for up to 100 people (accounts); a new person beyond them
/// needs the subscription ($2 a month or $12 a year). Writing in the accounts he has is never locked,
/// and everything he wrote stays his to read, send and export.
class Plus extends ChangeNotifier {
  Plus._();
  static final Plus I = Plus._();

  static const monthly = 'ledger.plus.monthly';
  static const yearly = 'ledger.plus.yearly';
  static const freePeople = 100;

  static const privacyUrl = 'https://www774475437-svg.github.io/smart-ledger/privacy.html';
  static const termsUrl = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';

  /// Only the phones sell it; elsewhere nothing is locked.
  static bool get sold => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  bool storeReady = false, busy = false;
  Map<String, ProductDetails> products = {};
  DateTime? _until; // the subscription is paid up to this day
  String message = '';
  StreamSubscription<List<PurchaseDetails>>? _sub;
  bool _started = false;

  int get people => Ledger.I.accounts.length;
  bool get inFree => people < freePeople;
  int get freeLeft => inFree ? freePeople - people : 0;
  bool get subscribed => _until != null && DateTime.now().isBefore(_until!);
  DateTime? get paidUntil => _until;

  /// May he add one more person? When the store cannot sell (no connection, products not ready), nothing is locked.
  bool get canAdd => !sold || inFree || subscribed || !storeReady || products.isEmpty;

  Future<void> init() async {
    if (_started) return;
    _started = true;
    final p = await SharedPreferences.getInstance();
    final u = p.getInt('plus_until');
    if (u != null) _until = DateTime.fromMillisecondsSinceEpoch(u);
    notifyListeners();
    Ledger.I.addListener(notifyListeners);
    if (!sold) return;
    try {
      final iap = InAppPurchase.instance;
      storeReady = await iap.isAvailable();
      if (!storeReady) return;
      _sub = iap.purchaseStream.listen(_onPurchases, onError: (_) {});
      final r = await iap.queryProductDetails({monthly, yearly});
      products = {for (final d in r.productDetails) d.id: d};
      notifyListeners();
      // what he bought before (on this phone or another with the same store account)
      await iap.restorePurchases();
    } catch (_) {
      storeReady = false;
    }
    notifyListeners();
  }

  /// Kept for the account: called when he signs in.
  Future<void> refresh() async => notifyListeners();

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final pd in list) {
      if (pd.status == PurchaseStatus.purchased || pd.status == PurchaseStatus.restored) {
        final ms = int.tryParse(pd.transactionDate ?? '');
        final from = ms == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(ms);
        // a few days of grace while the store renews
        final until = from.add(Duration(days: pd.productID == yearly ? 366 + 3 : 31 + 3));
        if (until.isAfter(DateTime.now()) && (_until == null || until.isAfter(_until!))) {
          _until = until;
          final p = await SharedPreferences.getInstance();
          await p.setInt('plus_until', until.millisecondsSinceEpoch);
        }
        message = '';
      } else if (pd.status == PurchaseStatus.error) {
        message = 'err';
      } else if (pd.status == PurchaseStatus.canceled) {
        message = '';
      }
      if (pd.pendingCompletePurchase) {
        try {
          await InAppPurchase.instance.completePurchase(pd);
        } catch (_) {}
      }
    }
    busy = false;
    notifyListeners();
  }

  Future<void> buy(String id) async {
    final d = products[id];
    if (d == null) return;
    busy = true;
    message = '';
    notifyListeners();
    try {
      await InAppPurchase.instance.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: d));
    } catch (_) {
      busy = false;
      message = 'err';
      notifyListeners();
    }
    // it can take long; the button comes back after a while
    Future.delayed(const Duration(seconds: 40), () {
      if (busy) {
        busy = false;
        notifyListeners();
      }
    });
  }

  Future<void> restore() async {
    busy = true;
    notifyListeners();
    try {
      await InAppPurchase.instance.restorePurchases();
    } catch (_) {}
    Future.delayed(const Duration(seconds: 6), () {
      busy = false;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
