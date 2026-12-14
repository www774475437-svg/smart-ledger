import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:home_widget/home_widget.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';

/// Hands the book's figures to the home-screen widgets (iPhone and Android): what he is owed and
/// what he owes, his boxes, the coming dues and the biggest debts. Words are sent already in his
/// language, so the widgets need no translations of their own.
class LedgerWidgets {
  static Timer? _t;
  static const _ios = MethodChannel('ledger/widgets');
  static const _android = ['BalanceWidget', 'BoxWidget', 'DuesWidget', 'TopWidget'];
  static bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
  static String _last = '';

  static void init() {
    if (!supported) return;
    Ledger.I.addListener(_soon);
    AppLifecycleListener(onResume: _soon, onPause: () => _send());
    _soon();
  }

  static void _soon() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 1500), _send);
  }

  static Map<String, String> data() {
    final l = Ledger.I;
    final cur = l.defaultCur;
    final t = l.totals()[cur] ?? Totals();
    final now = DateTime.now();
    final m = <String, String>{
      'rtl': uiRtl ? '1' : '0',
      'cur': curName(cur),
      'me': money(t.toMe),
      'iowe': money(t.iOwe),
      'net': money(t.net.abs()),
      'netpos': t.net >= 0 ? '1' : '0',
      'l_app': tr('دفتر الحسابات'),
      'l_me': tr('عنده لي'),
      'l_iowe': tr('عندي له'),
      'l_net': t.net >= 0 ? tr('الصافي لك') : tr('الصافي عليك'),
      'l_box': tr('مجموع خزائنك'),
      'l_spent': tr('صرف الشهر'),
      'l_in': tr('دخل الشهر'),
      'l_due': tr('المستحقات القادمة'),
      'l_top': tr('أكبر المبالغ التي لك'),
      'l_none': tr('لا شيء الآن'),
      'l_late': tr('متأخر'),
      'l_today': tr('اليوم'),
      'l_tomorrow': tr('غدًا'),
      'at': '${two(now.hour)}:${two(now.minute)}',
    };
    // the boxes, in the default currency
    var held = 0.0, spent = 0.0, inn = 0.0;
    final mStart = DateTime(now.year, now.month).millisecondsSinceEpoch;
    for (final c in l.cash.where((c) => c.cur == cur)) {
      held += c.income ? c.amount : -c.amount;
      if (c.date >= mStart && c.xfer.isEmpty) {
        if (c.income) {
          inn += c.amount;
        } else {
          spent += c.amount;
        }
      }
    }
    m['box'] = money(held);
    m['spent'] = money(spent);
    m['in'] = money(inn);
    // the next dues, nearest first
    final today = DateTime(now.year, now.month, now.day);
    final dues = l.reminders.where((r) => !r.done && l.account(r.acc) != null).toList()..sort((a, b) => a.date.compareTo(b.date));
    m['due_n'] = '${dues.length}';
    for (var i = 0; i < dues.length && i < 5; i++) {
      final r = dues[i];
      final d = DateTime.fromMillisecondsSinceEpoch(r.date);
      final day = DateTime(d.year, d.month, d.day);
      final diff = day.difference(today).inDays;
      m['due${i}_name'] = l.account(r.acc)!.name;
      m['due${i}_amt'] = r.amount == null ? '' : '${money(r.amount!)} ${curName(r.cur ?? cur)}';
      m['due${i}_when'] = diff < 0 ? tr('متأخر') : (diff == 0 ? tr('اليوم') : (diff == 1 ? tr('غدًا') : '${two(d.day)}/${two(d.month)}'));
      m['due${i}_late'] = diff < 0 ? '1' : '0';
    }
    // the biggest amounts owed to him, in the default currency
    final top = <(String, double)>[];
    for (final a in l.accounts.where((a) => !a.archived)) {
      final v = l.balances(a.id)[cur] ?? 0;
      if (v > 0) top.add((a.name, v));
    }
    top.sort((a, b) => b.$2.compareTo(a.$2));
    m['top_n'] = '${top.length}';
    for (var i = 0; i < top.length && i < 5; i++) {
      m['top${i}_name'] = top[i].$1;
      m['top${i}_amt'] = money(top[i].$2);
    }
    return m;
  }

  static Future<void> _send() async {
    if (!supported) return;
    try {
      final j = jsonEncode(data()..remove('at'));
      if (j == _last) return;
      _last = j;
      final full = jsonEncode(data());
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await _ios.invokeMethod('save', full);
      } else {
        await HomeWidget.saveWidgetData<String>('w_json', full);
        for (final n in _android) {
          await HomeWidget.updateWidget(qualifiedAndroidName: 'com.abualathari.smart_ledger.$n');
        }
      }
    } catch (e) {
      debugPrint('widgets: $e');
    }
  }
}
