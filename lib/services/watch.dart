import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/ledger.dart';
import '../data/smart.dart';
import '../l10n/tr.dart';
import 'plus.dart';

/// The Apple Watch: it is sent the names of the accounts with their balances, and it sends back the
/// lines he speaks or writes on his wrist; they are written here exactly as the lightbulb writes them.
class Watch with WidgetsBindingObserver {
  Watch._();
  static final Watch I = Watch._();

  static const _ch = MethodChannel('ledger/watch');
  Timer? _t;
  bool _on = false;

  void start() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS || _on) return;
    _on = true;
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'line') return _take(Map<String, dynamic>.from(c.arguments as Map));
      return null;
    });
    WidgetsBinding.instance.addObserver(this);
    Ledger.I.addListener(_soon);
    _soon();
    // what came from the watch while the app was closed
    Future.delayed(const Duration(seconds: 2), _waiting);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _waiting();
  }

  Future<void> _waiting() async {
    try {
      final l = await _ch.invokeMethod<List>('waiting');
      for (final m in l ?? const []) {
        _take(Map<String, dynamic>.from(jsonDecode(m as String) as Map));
      }
    } catch (_) {}
  }

  void _soon() {
    _t?.cancel();
    _t = Timer(const Duration(seconds: 2), _send);
  }

  /// The accounts, latest move first, each with the balance shown first in the app.
  Future<void> _send() async {
    final l = Ledger.I;
    final list = l.accounts.where((a) => !a.archived).toList()..sort((a, b) => l.lastMove(b.id).compareTo(l.lastMove(a.id)));
    final accs = <Map<String, Object>>[];
    for (final a in list.take(60)) {
      final (cur, v) = l.mainBalance(a);
      accs.add({'n': a.name, 'b': v == 0 ? tr('الحساب خالص') : '${balanceWords(v)} ${money(v.abs())} ${curName(cur)}', 's': v > 0 ? 1 : (v < 0 ? -1 : 0)});
    }
    try {
      await _ch.invokeMethod('accounts', {
        'accs': jsonEncode(accs),
        'curs': jsonEncode(l.currencies),
        'cur': l.defaultCur,
        'words': jsonEncode({
          'title': tr('دفتر الحسابات'),
          'speak': tr('اكتب كما تتكلم'),
          'hint': tr('مثال: عند ناصر 50 دولار حق الباقة'),
          'pick': tr('لمن هذا القيد؟'),
          'asSaid': tr('كما في الجملة'),
          'toMe': tr('عنده لي'),
          'iOwe': tr('عندي له'),
          'amount': tr('المبلغ'),
          'note': tr('ملاحظة'),
          'save': tr('سجّل'),
          'sending': tr('يُرسل إلى الجوال…'),
          'queued': tr('أُرسل، ويُسجَّل حين يُفتح الدفتر في الجوال'),
          'accounts': tr('الحسابات'),
          'empty': tr('افتح الدفتر في الجوال لتظهر حساباتك هنا'),
          'search': tr('بحث'),
        }),
      });
    } catch (_) {}
  }

  /// One line from the watch: «t» what he said, «a» the account he picked, or the line itself
  /// («a», «m» amount, «d» 1 owed to him / -1 he owes, «c» currency, «n» note). Returns what is shown on his wrist.
  Map<String, Object> _take(Map<String, dynamic> m) {
    final l = Ledger.I;
    if (!l.loaded) return {'ok': false, 'a': tr('افتح الدفتر في الجوال ثم أعد المحاولة')};
    if (!Plus.I.canWrite) return {'ok': false, 'a': tr('بلغت حدّ الدفتر المجاني، اشترك من الجوال لتكمل')};
    final text = (m['t'] as String? ?? '').trim();
    final picked = (m['a'] as String? ?? '').trim();
    String name;
    double? amount;
    int? dir;
    String? cur;
    var note = (m['n'] as String? ?? '').trim();
    Account? acc;
    if (text.isNotEmpty) {
      final u = understand(text, l);
      acc = picked.isNotEmpty ? l.findByName(picked) : (u.account ?? (u.choices.isNotEmpty ? null : l.findByName(u.name)));
      if (picked.isEmpty && acc == null && u.choices.length > 1) return {'ok': false, 'a': tr('أكثر من حساب بهذا الاسم، اختر الحساب من القائمة')};
      name = acc?.name ?? (picked.isNotEmpty ? picked : u.name);
      amount = u.amount;
      dir = u.dir;
      cur = u.cur;
      if (note.isEmpty) note = u.note;
    } else {
      name = picked;
      acc = l.findByName(picked);
      amount = (m['m'] as num?)?.toDouble();
      final d = (m['d'] as num?)?.toInt();
      dir = d == null ? null : (d >= 0 ? kOwedToMe : kIOwe);
      cur = m['c'] as String?;
    }
    if (name.isEmpty) return {'ok': false, 'a': tr('لم أعرف لمن القيد، اختر الحساب')};
    if (amount == null || amount <= 0) return {'ok': false, 'a': tr('لم أفهم المبلغ، قل الرقم بوضوح')};
    if (dir == null) return {'ok': false, 'a': tr('قل «عنده لي» أو «عندي له»')};
    if (acc == null) {
      if (!Plus.I.canAdd) return {'ok': false, 'a': tr('بلغت حدّ الأشخاص في الدفتر المجاني، اشترك من الجوال لتكمل')};
      acc = l.addAccount(name);
    }
    final c = (cur == null || cur.isEmpty) ? acc.cur : cur;
    final e = l.addEntry(acc: acc.id, amount: amount, dir: dir, cur: c, note: note);
    Ledger.onNewLine?.call(e);
    Plus.I.used('watch');
    final b = l.balances(acc.id)[c] ?? 0;
    return {'ok': true, 'a': tr('سُجّل لـ{0} • {1}', [acc.name, b == 0 ? tr('الحساب خالص') : '${balanceWords(b)} ${money(b.abs())} ${curName(c)}'])};
  }
}
