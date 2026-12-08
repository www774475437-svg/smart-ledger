import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';

/// «الاشتراك»: the book is free for up to 100 people (accounts) and 350 lines written in all; past
/// either, the subscription is needed to go on ($2 a month or $12 a year). Changing or deleting old
/// lines is never locked, and everything he wrote stays his to read, send and export. The lines are
/// counted as written, so deleting some does not give them back.
class Plus extends ChangeNotifier {
  Plus._();
  static final Plus I = Plus._();

  static const monthly = 'ledger.plus.monthly';
  static const yearly = 'ledger.plus.yearly';
  /// Support of one time, of the size he picks.
  static const tips = ['ledger.tip.1', 'ledger.tip.3', 'ledger.tip.5', 'ledger.tip.10'];
  /// The free limits; the developer can change them from his panel (kept in Firebase «meta/config»).
  static int freePeople = 100;
  static int freeLines = 350;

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

  int written = 0; // lines written, all told
  int get people => Ledger.I.accounts.length;
  bool get peopleFree => people < freePeople;
  bool get linesFree => written < freeLines;
  bool get inFree => peopleFree && linesFree;
  int get linesLeft => linesFree ? freeLines - written : 0;
  int get peopleLeft => peopleFree ? freePeople - people : 0;
  bool get _open => !sold || subscribed || !storeReady || products.isEmpty;
  bool granted = false; // opened for free by the developer
  bool asked = false; // he asked for a review
  bool get subscribed => granted || (_until != null && DateTime.now().isBefore(_until!));
  DateTime? get paidUntil => _until;

  /// The member's things (icons, statement looks, logo, sending by himself…): his when he subscribes;
  /// where nothing is sold (the computers, the website) they are open.
  bool get member => !sold || subscribed;

  /// The plan he pays for now: [monthly], [yearly], or '' (none, or opened for free).
  String plan = '';
  bool get onMonthly => plan == monthly && !granted;
  PurchaseDetails? _monthlyPd; // kept to move him to the year on Google Play
  int _planAt = 0, _since = 0;
  int tipCount = 0;
  double tipSum = 0;

  /// How often he used each thing (numbers only, nothing of what he wrote), for the developer's count.
  final Map<String, int> use = {};

  /// The store's own page of his subscriptions, where he changes or cancels the plan.
  static String get manageUrl => !kIsWeb && Platform.isAndroid
      ? 'https://play.google.com/store/account/subscriptions?package=com.abualathari.smart_ledger'
      : 'https://apps.apple.com/account/subscriptions';

  /// One more use of [k] (pdf, excel, wa, sms, auto, smart, remind, style, logo, icon, photo…).
  Future<void> used(String k) async {
    use[k] = (use[k] ?? 0) + 1;
    final p = await SharedPreferences.getInstance();
    await p.setString('plus_use', use.entries.map((e) => '${e.key}=${e.value}').join(','));
    _sent = '';
  }

  /// May he add one more person / write one more line? When the store cannot sell (no connection,
  /// products not ready), nothing is locked.
  bool get canAdd => _open || peopleFree;
  bool get canWrite => _open || linesFree;

  Future<void> init() async {
    if (_started) return;
    _started = true;
    final p = await SharedPreferences.getInstance();
    final u = p.getInt('plus_until');
    if (u != null) _until = DateTime.fromMillisecondsSinceEpoch(u);
    asked = p.getBool('plus_asked') ?? false;
    plan = p.getString('plus_plan') ?? '';
    _planAt = p.getInt('plus_plan_at') ?? 0;
    _since = p.getInt('plus_since') ?? 0;
    tipCount = p.getInt('plus_tips') ?? 0;
    tipSum = p.getDouble('plus_tipsum') ?? 0;
    for (final kv in (p.getString('plus_use') ?? '').split(',')) {
      final i = kv.indexOf('=');
      if (i > 0) use[kv.substring(0, i)] = int.tryParse(kv.substring(i + 1)) ?? 0;
    }
    granted = p.getBool('plus_granted') ?? false;
    freePeople = p.getInt('plus_fp') ?? freePeople;
    freeLines = p.getInt('plus_fl') ?? freeLines;
    final have = Ledger.I.entries.length;
    written = p.getInt('plus_written') ?? have;
    if (written < have) written = have;
    await p.setInt('plus_written', written);
    notifyListeners();
    Ledger.I.addListener(notifyListeners);
    if (!sold) return;
    try {
      final iap = InAppPurchase.instance;
      storeReady = await iap.isAvailable();
      if (!storeReady) return;
      _sub = iap.purchaseStream.listen(_onPurchases, onError: (_) {});
      final r = await iap.queryProductDetails({monthly, yearly, ...tips});
      products = {for (final d in r.productDetails) d.id: d};
      notifyListeners();
      // what he bought before (on this phone or another with the same store account)
      await iap.restorePurchases();
    } catch (_) {
      storeReady = false;
    }
    notifyListeners();
  }

  /// Called when he signs in: the developer's limits, and his own numbers sent for the developer's count.
  Future<void> refresh() async {
    try {
      final db = FirebaseFirestore.instance;
      final c = await db.collection('meta').doc('config').get();
      final m = c.data();
      if (m != null) {
        freePeople = (m['freePeople'] as num?)?.toInt() ?? freePeople;
        freeLines = (m['freeLines'] as num?)?.toInt() ?? freeLines;
        final p = await SharedPreferences.getInstance();
        await p.setInt('plus_fp', freePeople);
        await p.setInt('plus_fl', freeLines);
        // a word from the developer to everyone, or to the members, or to the others
        final n = m['news'];
        if (n is Map) {
          final at = (n['at'] as num?)?.toInt() ?? 0;
          final to = '${n['to'] ?? 'all'}';
          final fits = to == 'all' || (to == 'subs' && subscribed) || (to == 'free' && !subscribed);
          if (fits && at > (p.getInt('plus_news') ?? 0) && '${n['t'] ?? ''}'.trim().isNotEmpty) {
            news = '${n['t']}'.trim();
            _newsAt = at;
          }
        }
      }
      // opened for free by the developer?
      final u = FirebaseAuth.instance.currentUser;
      if (u != null) {
        final me = await db.collection('users').doc(u.uid).get();
        granted = me.data()?['grant'] == true;
        final p = await SharedPreferences.getInstance();
        await p.setBool('plus_granted', granted);
      }
    } catch (_) {}
    notifyListeners();
    await report();
  }

  String _sent = '';

  /// His numbers kept with his record (lines, people, subscribed), so the developer can count them.
  Future<void> report() async {
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return;
      final now = '$written|$people|$subscribed|$plan|$tipCount|${use.length}';
      if (now == _sent) return;
      await FirebaseFirestore.instance.collection('users').doc(u.uid).update({
        'w': written,
        'p': people,
        'sub': subscribed,
        if (_until != null) 'subUntil': Timestamp.fromDate(_until!),
        // the plan as it is now: monthly, yearly, opened free, or none
        'plan': granted ? 'g' : (subscribed ? (plan == yearly ? 'y' : 'm') : 'x'),
        // he was a member and is no longer
        'lapsed': !subscribed && _until != null,
        if (_since > 0) 'subSince': Timestamp.fromMillisecondsSinceEpoch(_since),
        if (tipCount > 0) 'tips': tipCount,
        if (tipSum > 0) 'tipSum': double.parse(tipSum.toStringAsFixed(2)),
        for (final e in use.entries) 'u_${e.key}': e.value,
        'seen': FieldValue.serverTimestamp(),
      });
      _sent = now;
    } catch (_) {}
  }

  /// A word from the developer, shown once.
  String news = '';
  int _newsAt = 0;
  Future<void> newsSeen() async {
    news = '';
    (await SharedPreferences.getInstance()).setInt('plus_news', _newsAt);
  }

  /// The developer sends a word to everyone ('all'), the members ('subs') or the others ('free').
  Future<bool> sendNews(String text, String to) async {
    try {
      await FirebaseFirestore.instance.collection('meta').doc('config').set({
        'news': {'t': text, 'to': to, 'at': DateTime.now().millisecondsSinceEpoch}
      }, SetOptions(merge: true));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The developer changes the free limits for everyone.
  Future<bool> setLimits(int people, int lines) async {
    try {
      await FirebaseFirestore.instance.collection('meta').doc('config').set({'freePeople': people, 'freeLines': lines}, SetOptions(merge: true));
      freePeople = people;
      freeLines = lines;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// One more line written (the book tells of each).
  Future<void> wrote() async {
    written++;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setInt('plus_written', written);
    // sent now and then, and at the edge of the free lines
    if (written % 10 == 0 || written == freeLines) unawaited(report());
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final pd in list) {
      if (tips.contains(pd.productID)) {
        if (pd.status == PurchaseStatus.purchased) {
          message = 'tip';
          tipCount++;
          tipSum += products[pd.productID]?.rawPrice ?? 0;
          final p = await SharedPreferences.getInstance();
          await p.setInt('plus_tips', tipCount);
          await p.setDouble('plus_tipsum', tipSum);
          _sent = '';
        }
        if (pd.status == PurchaseStatus.error) message = '';
        if (pd.pendingCompletePurchase) {
          try {
            await InAppPurchase.instance.completePurchase(pd);
          } catch (_) {}
        }
        continue;
      }
      if (pd.status == PurchaseStatus.purchased || pd.status == PurchaseStatus.restored) {
        final ms = int.tryParse(pd.transactionDate ?? '');
        final from = ms == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(ms);
        // a few days of grace while the store renews
        final until = from.add(Duration(days: pd.productID == yearly ? 366 + 3 : 31 + 3));
        if (pd.productID == monthly) _monthlyPd = pd;
        final p = await SharedPreferences.getInstance();
        if (until.isAfter(DateTime.now()) && (_until == null || until.isAfter(_until!))) {
          _until = until;
          await p.setInt('plus_until', until.millisecondsSinceEpoch);
        }
        // the plan he is on: that of his latest purchase still running (known also when the purchase
        // was made before the app kept it)
        final at = from.millisecondsSinceEpoch;
        if (until.isAfter(DateTime.now()) && (plan.isEmpty || at >= _planAt)) {
          plan = pd.productID;
          _planAt = at;
          await p.setString('plus_plan', plan);
          await p.setInt('plus_plan_at', at);
        }
        if (_since == 0 || at < _since) {
          _since = at;
          await p.setInt('plus_since', at);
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
    unawaited(report());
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

  /// From the month to the year: on the iPhone the store moves him itself (the two are one group);
  /// on Google Play the old monthly purchase is named so it is replaced, not doubled.
  Future<void> toYearly() async {
    final d = products[yearly];
    if (d == null) return;
    if (!Platform.isAndroid || _monthlyPd is! GooglePlayPurchaseDetails) return buy(yearly);
    busy = true;
    message = '';
    notifyListeners();
    try {
      await InAppPurchase.instance.buyNonConsumable(
          purchaseParam: GooglePlayPurchaseParam(productDetails: d, changeSubscriptionParam: ChangeSubscriptionParam(oldPurchaseDetails: _monthlyPd! as GooglePlayPurchaseDetails)));
    } catch (_) {
      busy = false;
      message = 'err';
      notifyListeners();
    }
    Future.delayed(const Duration(seconds: 40), () {
      if (busy) {
        busy = false;
        notifyListeners();
      }
    });
  }

  /// Support of one time.
  Future<void> tip(String id) async {
    final d = products[id];
    if (d == null) return;
    busy = true;
    message = '';
    notifyListeners();
    try {
      await InAppPurchase.instance.buyConsumable(purchaseParam: PurchaseParam(productDetails: d));
    } catch (_) {}
    Future.delayed(const Duration(seconds: 30), () {
      if (busy) {
        busy = false;
        notifyListeners();
      }
    });
  }

  /// He asks the developer to open more for free; it lands in «خانة المطوّر».
  Future<bool> askReview(String text) async {
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return false;
      final me = await FirebaseFirestore.instance.collection('users').doc(u.uid).get();
      await FirebaseFirestore.instance.collection('requests').doc(u.uid).set({
        'text': text.length > 600 ? text.substring(0, 600) : text,
        'name': '${me.data()?['name'] ?? ''}',
        'num': me.data()?['num'] ?? 0,
        'w': written,
        'p': people,
        'at': FieldValue.serverTimestamp(),
        'open': true,
      });
      asked = true;
      final p = await SharedPreferences.getInstance();
      await p.setBool('plus_asked', true);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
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
