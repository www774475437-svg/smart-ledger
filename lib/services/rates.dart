import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';

/// Today's exchange rates, kept as «how many of this currency make one dollar».
/// They come from the internet once a day; any of them can be written by hand instead
/// (the Yemeni rial has one price in Sanaa and another in Aden, and the internet knows neither well).
class Rates extends ChangeNotifier {
  Rates._();
  static final Rates I = Rates._();

  static const _k = 'rates_v1';

  /// The international code of the currencies he is likely to use, by their Arabic names.
  static const codes = <String, String>{
    'دولار': 'USD',
    'ريال سعودي': 'SAR',
    'سعودي': 'SAR',
    'ريال يمني': 'YER',
    'يمني': 'YER',
    'درهم': 'AED',
    'درهم إماراتي': 'AED',
    'جنيه': 'EGP',
    'جنيه مصري': 'EGP',
    'يورو': 'EUR',
    'دينار كويتي': 'KWD',
    'دينار أردني': 'JOD',
    'ريال قطري': 'QAR',
    'ريال عماني': 'OMR',
    'دينار بحريني': 'BHD',
    'ليرة تركية': 'TRY',
    'جنيه إسترليني': 'GBP',
    'دولار كندي': 'CAD',
    'روبية': 'INR',
  };

  Map<String, double> _net = {}; // by code, units per dollar
  final Map<String, double> manual = {}; // by his currency name, units per dollar
  int fetchedAt = 0;
  bool loading = false;
  String? error;

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_k);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        _net = {for (final e in ((j['net'] ?? {}) as Map).entries) e.key as String: (e.value as num).toDouble()};
        manual
          ..clear()
          ..addAll({for (final e in ((j['man'] ?? {}) as Map).entries) e.key as String: (e.value as num).toDouble()});
        fetchedAt = (j['at'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    notifyListeners();
    if (DateTime.now().millisecondsSinceEpoch - fetchedAt > 12 * 3600 * 1000) refresh();
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_k, jsonEncode({'net': _net, 'man': manual, 'at': fetchedAt}));
  }

  /// Brings today's prices from the internet.
  Future<bool> refresh() async {
    if (loading) return false;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final r = await http.get(Uri.parse('https://open.er-api.com/v6/latest/USD')).timeout(const Duration(seconds: 15));
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final rates = j['rates'] as Map<String, dynamic>?;
      if (r.statusCode != 200 || rates == null) throw 'bad';
      _net = {for (final e in rates.entries) e.key: (e.value as num).toDouble()};
      fetchedAt = DateTime.now().millisecondsSinceEpoch;
      await _save();
      return true;
    } catch (_) {
      error = tr('تعذّر جلب الأسعار، تأكد من الإنترنت');
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  String? codeOf(String cur) => codes[cur.trim()];

  /// How many of [cur] make one dollar; null when it is not known (write it by hand).
  double? perDollar(String cur) {
    final m = manual[cur];
    if (m != null && m > 0) return m;
    final c = codeOf(cur);
    if (c == 'USD') return 1;
    return c == null ? null : _net[c];
  }

  bool isManual(String cur) => manual[cur] != null;

  void setManual(String cur, double? v) {
    if (v == null || v <= 0) {
      manual.remove(cur);
    } else {
      manual[cur] = v;
    }
    _save();
    notifyListeners();
  }

  /// [amount] of [from] written in [to]; null when a price is missing.
  double? convert(double amount, String from, String to) {
    if (from == to) return amount;
    final a = perDollar(from), b = perDollar(to);
    if (a == null || b == null || a == 0) return null;
    return amount / a * b;
  }

  /// Everything he is owed and owes (one group or the whole book) written in one currency.
  /// The currencies that have no price are named in [missing].
  ({double toMe, double iOwe, List<String> missing}) totalIn(String to, {String? groupId}) {
    double a = 0, b = 0;
    final miss = <String>[];
    for (final e in Ledger.I.totals(groupId: groupId).entries) {
      final x = convert(e.value.toMe, e.key, to);
      final y = convert(e.value.iOwe, e.key, to);
      if (x == null || y == null) {
        miss.add(e.key);
        continue;
      }
      a += x;
      b += y;
    }
    return (toMe: a, iOwe: b, missing: miss);
  }
}
