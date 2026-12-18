import 'logos.dart';
import 'dart:async';
import 'dart:convert';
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
  static int freePeople = 1000;
  static int freeLines = 1000;
  /// «عرض الإطلاق»: every new book has all the member's things for so many days (0: no offer).
  static int launchDays = 30;
  /// He is told once when so few free lines are left.
  static int warnLeft = 50;
  /// When this book began on this phone or with this account (ms).
  int start = 0;
  DateTime get launchEnd => DateTime.fromMillisecondsSinceEpoch(start).add(Duration(days: launchDays));
  /// Inside the launch offer: everything is open, as for a member.
  bool get launch => sold && !subscribed && launchDays > 0 && start > 0 && DateTime.now().isBefore(launchEnd);
  int get launchLeft => launch ? launchEnd.difference(DateTime.now()).inHours ~/ 24 + 1 : 0;
  /// The free lines are nearly spent (and no offer or membership covers him).
  bool get nearEnd => sold && !subscribed && !launch && linesFree && linesLeft <= warnLeft;
  /// About how many months his free lines last at his own pace; null until he has used the book a while.
  int? get monthsLeft {
    if (start <= 0 || !linesFree) return null;
    final days = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(start)).inDays;
    if (days < 7 || written < 10) return null;
    final m = (linesLeft / (written / days) / 30).round();
    return m < 1 ? 1 : m;
  }
  /// The helper that reads lines and answers questions (Gemini through Firebase): on unless the
  /// developer turns it off («meta/config»: ai: false; and aiModels, aiSmart, aiChat, aiDay).
  static bool aiOn = true;
  static List<String> aiModels = ['gemma-4-31b-it', 'gemma-4-26b-a4b-it', 'gemini-3.1-flash-lite'];
  /// A non-member's tries: lines read in a month, and questions asked in a day.
  static int aiSmartFree = 70;
  static int aiChatFree = 10;
  /// The widest any one phone may ask in a day, member or not.
  static int aiMemberDay = 300;

  /// Messages sent by themselves that a non-member has, once, for all his people together.
  static int freeAuto = 100;

  /// Banks and wallets the developer added from his panel («CC|name»), beside the list in the app.
  static List<String> extraPay = [];
  Future<bool> addPay(String line) async {
    try {
      await FirebaseFirestore.instance.collection('meta').doc('config').set({
        'pay': FieldValue.arrayUnion([line])
      }, SetOptions(merge: true));
      if (!extraPay.contains(line)) extraPay = [...extraPay, line];
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  int autoUsed = 0;
  int get autoLeft => (freeAuto - autoUsed).clamp(0, 1 << 30);
  bool get autoOk => member || autoLeft > 0;

  /// [n] more messages went by themselves; counted for the non-member.
  Future<void> countAuto(int n) async {
    if (n <= 0 || member) return;
    autoUsed += n;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setInt('auto_used', autoUsed);
      final u = FirebaseAuth.instance.currentUser?.uid;
      if (u != null) await FirebaseFirestore.instance.collection('users').doc(u).set({'autoUsed': autoUsed}, SetOptions(merge: true));
    } catch (_) {}
  }
  /// The ready shortcut for sending by itself (an iCloud link the developer set), or ''.
  static String shortcutUrl = kShortcut;
  /// The shortcut the developer made and shared from iCloud; the panel can put another in its place.
  static const kShortcut = 'https://www.icloud.com/shortcuts/d6f6617e16e84821a915af6934ae5b40';

  /// The developer sets the shortcut's link for everyone.
  Future<bool> setShortcut(String url) async {
    try {
      await FirebaseFirestore.instance.collection('meta').doc('config').set({'shortcut': url.trim()}, SetOptions(merge: true));
      shortcutUrl = url.trim();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  static const privacyUrl = 'https://www774475437-svg.github.io/smart-ledger/privacy.html';
  static const termsUrl = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';

  /// Only the phones sell it; elsewhere nothing is locked.
  static bool get sold => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  bool storeReady = false, busy = false;
  Map<String, ProductDetails> products = {};
  /// What the store says he bought, one per subscription: key → {u: paid up to (ms), p: product,
  /// a: bought at (ms), o: the ledger account named at the purchase, or ''}.
  final Map<String, Map<String, dynamic>> _ents = {};
  /// Which ledger account each subscription belongs to, as kept on this phone.
  final Map<String, String> _owners = {};
  /// The subscriptions kept with the signed-in account in Firebase (so they follow him to another phone).
  final Set<String> _mine = {};
  static String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';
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
  bool get _open => !sold || subscribed || launch || !storeReady || products.isEmpty;
  bool granted = false; // opened for free by the developer
  bool asked = false; // he asked for a review
  bool get subscribed => granted || _best != null;
  DateTime? get paidUntil => _best == null ? null : DateTime.fromMillisecondsSinceEpoch(_best!['u'] as int);
  DateTime? get _until => paidUntil ?? _anyUntil;
  DateTime? _anyUntil;

  bool _live(Map<String, dynamic> e) => (e['u'] as int) > DateTime.now().millisecondsSinceEpoch;

  /// The ledger account a subscription belongs to, or null when nobody has it yet.
  String? ownerOf(String k) {
    final o = '${_ents[k]?['o'] ?? ''}';
    if (o.isNotEmpty) return o;
    if (_owners[k] != null) return _owners[k];
    if (_mine.contains(k)) return _uid;
    return null;
  }

  /// His running subscription: the latest one that is his (on the computers, without an account, any).
  Map<String, dynamic>? get _best {
    Map<String, dynamic>? b;
    _ents.forEach((k, e) {
      if (!_live(e)) return;
      if (_uid.isNotEmpty && ownerOf(k) != _uid) return;
      if (b == null || (e['a'] as int) > (b!['a'] as int)) b = e;
    });
    return b;
  }

  /// The store on this phone pays for a subscription that belongs to another ledger account.
  bool get otherOwns => !subscribed && _ents.entries.any((x) => _live(x.value) && ownerOf(x.key) != null && ownerOf(x.key) != _uid);

  /// A subscription from before they were tied to an account: he can take it for this account.
  String? get unbound {
    for (final x in _ents.entries) {
      if (_live(x.value) && ownerOf(x.key) == null) return x.key;
    }
    return null;
  }

  /// This subscription is for the signed-in account from now on.
  Future<void> claim(String k) async {
    final u = _uid;
    if (u.isEmpty) return;
    _owners[k] = u;
    _mine.add(k);
    final p = await SharedPreferences.getInstance();
    await p.setString('plus_owners', jsonEncode(_owners));
    await p.setStringList('plus_mine_$u', _mine.toList());
    try {
      await FirebaseFirestore.instance.collection('users').doc(u).update({'subKeys': FieldValue.arrayUnion([k])});
    } catch (_) {}
    _sent = '';
    notifyListeners();
    unawaited(report());
  }

  Future<void> _loadMine() async {
    _mine.clear();
    final u = _uid;
    final p = await SharedPreferences.getInstance();
    if (u.isEmpty) {
      granted = false;
    } else {
      _mine.addAll(p.getStringList('plus_mine_$u') ?? const []);
      granted = p.getBool('plus_granted_$u') ?? false;
    }
    notifyListeners();
  }

  /// The member's things (icons, statement looks, logo, sending by himself…): his when he subscribes;
  /// where nothing is sold (the computers, the website) they are open.
  bool get member => !sold || subscribed || launch;

  /// The plan he pays for now: [monthly], [yearly], or '' (none, or opened for free).
  String get plan => granted ? '' : '${_best?['p'] ?? ''}';
  bool get onMonthly => plan == monthly && !granted;
  PurchaseDetails? _monthlyPd; // kept to move him to the year on Google Play
  int _since = 0;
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
  bool get canWrite => (_open && written < memberLines) || linesFree;

  /// Members write up to a million lines.
  static const memberLines = 1000000;

  Future<void> init() async {
    if (_started) return;
    _started = true;
    final p = await SharedPreferences.getInstance();
    try {
      final e = jsonDecode(p.getString('plus_ents') ?? '{}') as Map;
      e.forEach((k, v) => _ents['$k'] = Map<String, dynamic>.from(v as Map));
      final o = jsonDecode(p.getString('plus_owners') ?? '{}') as Map;
      o.forEach((k, v) => _owners['$k'] = '$v');
    } catch (_) {}
    // what was kept before the subscriptions were tied to an account
    final old = p.getInt('plus_until');
    if (_ents.isEmpty && old != null) {
      _ents['old'] = {'u': old, 'p': p.getString('plus_plan') ?? monthly, 'a': p.getInt('plus_plan_at') ?? 0, 'o': ''};
    }
    await _loadMine();
    FirebaseAuth.instance.authStateChanges().listen((_) {
      _sent = '';
      _loadMine();
    });
    asked = p.getBool('plus_asked') ?? false;
    _since = p.getInt('plus_since') ?? 0;
    tipCount = p.getInt('plus_tips') ?? 0;
    tipSum = p.getDouble('plus_tipsum') ?? 0;
    for (final kv in (p.getString('plus_use') ?? '').split(',')) {
      final i = kv.indexOf('=');
      if (i > 0) use[kv.substring(0, i)] = int.tryParse(kv.substring(i + 1)) ?? 0;
    }
    shortcutUrl = p.getString('plus_sc') ?? kShortcut;
    freeAuto = p.getInt('plus_fa') ?? freeAuto;
    autoUsed = p.getInt('auto_used') ?? 0;
    if (shortcutUrl.isEmpty) shortcutUrl = kShortcut;
    // limits kept before the launch offer (100 people, 350 lines) are not carried over
    if (p.getInt('plus_v') == 2) {
      freePeople = p.getInt('plus_fp') ?? freePeople;
      freeLines = p.getInt('plus_fl') ?? freeLines;
      launchDays = p.getInt('plus_ld') ?? launchDays;
      warnLeft = p.getInt('plus_wl') ?? warnLeft;
    }
    extraPay = p.getStringList('plus_pay') ?? extraPay;
    aiOn = p.getBool('plus_ai') ?? aiOn;
    aiModels = p.getStringList('plus_aim') ?? aiModels;
    aiSmartFree = p.getInt('plus_ais') ?? aiSmartFree;
    aiChatFree = p.getInt('plus_aic') ?? aiChatFree;
    aiMemberDay = p.getInt('plus_aid') ?? aiMemberDay;
    start = p.getInt('plus_start') ?? 0;
    if (start == 0) {
      start = DateTime.now().millisecondsSinceEpoch;
      await p.setInt('plus_start', start);
    }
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
        if ((m['v'] as num?)?.toInt() == 2) {
          freePeople = (m['freePeople'] as num?)?.toInt() ?? freePeople;
          freeLines = (m['freeLines'] as num?)?.toInt() ?? freeLines;
          launchDays = (m['launchDays'] as num?)?.toInt() ?? launchDays;
          warnLeft = (m['warnLeft'] as num?)?.toInt() ?? warnLeft;
        }
        freeAuto = (m['freeAuto'] as num?)?.toInt() ?? freeAuto;
        final p = await SharedPreferences.getInstance();
        aiOn = m['ai'] != false;
        if (m['aiModels'] is List && (m['aiModels'] as List).isNotEmpty) aiModels = [for (final x in m['aiModels'] as List) '$x'];
        aiSmartFree = (m['aiSmart'] as num?)?.toInt() ?? aiSmartFree;
        aiChatFree = (m['aiChat'] as num?)?.toInt() ?? aiChatFree;
        aiMemberDay = (m['aiDay'] as num?)?.toInt() ?? aiMemberDay;
        await p.setBool('plus_ai', aiOn);
        await p.setStringList('plus_aim', aiModels);
        await p.setInt('plus_ais', aiSmartFree);
        await p.setInt('plus_aic', aiChatFree);
        await p.setInt('plus_aid', aiMemberDay);
        if (m['pay'] is List) {
          extraPay = [for (final x in m['pay'] as List) '$x'];
          await p.setStringList('plus_pay', extraPay);
        }
        await p.setInt('plus_fa', freeAuto);
        // the banks' pictures: read again only when their number moved
        Logos.I.sync((m['lv'] as num?)?.toInt() ?? 0);
        final sc = '${m['shortcut'] ?? ''}'.trim();
        shortcutUrl = sc.isEmpty ? kShortcut : sc;
        await p.setString('plus_sc', shortcutUrl);
        await p.setInt('plus_fp', freePeople);
        await p.setInt('plus_fl', freeLines);
        await p.setInt('plus_ld', launchDays);
        await p.setInt('plus_wl', warnLeft);
        await p.setInt('plus_v', 2);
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
        final au = (me.data()?['autoUsed'] as num?)?.toInt() ?? 0;
        if (au > autoUsed) autoUsed = au;
        // the launch offer counts from the account's first day, whichever phone he is on
        final st = (me.data()?['start'] as num?)?.toInt() ?? 0;
        if (st > 0 && st < start) {
          start = st;
          await (await SharedPreferences.getInstance()).setInt('plus_start', start);
        } else if (st == 0 || st > start) {
          try {
            await db.collection('users').doc(u.uid).set({'start': start}, SetOptions(merge: true));
          } catch (_) {}
        }
        final keys = me.data()?['subKeys'];
        if (keys is List) _mine.addAll(keys.map((e) => '$e'));
        final p = await SharedPreferences.getInstance();
        await p.setBool('plus_granted_${u.uid}', granted);
        await p.setStringList('plus_mine_${u.uid}', _mine.toList());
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
        'lapsed': !subscribed && _until != null && _best == null,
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
  Future<bool> setLimits(int people, int lines, [int? auto, int? days, int? warn]) async {
    try {
      await FirebaseFirestore.instance.collection('meta').doc('config').set({
        'v': 2,
        'freePeople': people,
        'freeLines': lines,
        if (auto != null) 'freeAuto': auto,
        if (days != null) 'launchDays': days,
        if (warn != null) 'warnLeft': warn,
      }, SetOptions(merge: true));
      freePeople = people;
      freeLines = lines;
      if (auto != null) freeAuto = auto;
      if (days != null) launchDays = days;
      if (warn != null) warnLeft = warn;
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
        final k = _keyOf(pd);
        final at = from.millisecondsSinceEpoch;
        final had = _ents[k];
        if (had == null || at >= (had['a'] as int)) {
          _ents[k] = {'u': until.millisecondsSinceEpoch, 'p': pd.productID, 'a': at, 'o': _ownerNamed(pd)};
        }
        _ents.remove('old');
        await p.setString('plus_ents', jsonEncode(_ents));
        // bought just now in this account: it is his
        if (pd.status == PurchaseStatus.purchased && _uid.isNotEmpty && ownerOf(k) == null) await claim(k);
        if (ownerOf(k) == _uid && (_since == 0 || at < _since)) {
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

  /// The same subscription keeps one key through its renewals.
  static String _keyOf(PurchaseDetails pd) {
    try {
      if (pd is GooglePlayPurchaseDetails) return 'g:${pd.billingClientPurchase.purchaseToken}';
      final o = (pd as dynamic).skPaymentTransaction?.originalTransaction?.transactionIdentifier;
      if (o != null && '$o'.isNotEmpty) return 'a:$o';
    } catch (_) {}
    return 'a:${pd.purchaseID ?? pd.productID}';
  }

  /// The ledger account the store kept with the purchase, if it kept one.
  static String _ownerNamed(PurchaseDetails pd) {
    try {
      if (pd is GooglePlayPurchaseDetails) return pd.billingClientPurchase.obfuscatedAccountId ?? '';
    } catch (_) {}
    return '';
  }

  Future<void> buy(String id) async {
    final d = products[id];
    if (d == null) return;
    if (otherOwns) {
      message = 'other';
      notifyListeners();
      return;
    }
    busy = true;
    message = '';
    notifyListeners();
    try {
      await InAppPurchase.instance.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: d, applicationUserName: _uid.isEmpty ? null : _uid));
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
          purchaseParam: GooglePlayPurchaseParam(productDetails: d, applicationUserName: _uid.isEmpty ? null : _uid, changeSubscriptionParam: ChangeSubscriptionParam(oldPurchaseDetails: _monthlyPd! as GooglePlayPurchaseDetails)));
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
