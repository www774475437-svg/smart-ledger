import 'ledger.dart';

/// What was understood from a sentence written as one speaks: «عند ناصر 50 دولار حق الباقة».
class Understood {
  Account? account;
  String? newName;
  double? amount;
  int? dir;
  String? cur;
  String note = '';

  String get name => account?.name ?? newName ?? '';
  bool get ready => name.isNotEmpty && (amount ?? 0) > 0 && dir != null;
}

/// Words that mean he is owed (the other owes him).
const _toMe = [
  'عنده لي',
  'عليه لي',
  'اعطيته',
  'أعطيته',
  'عطيته',
  'سلفته',
  'سلّفته',
  'اقرضته',
  'أقرضته',
  'دينته',
  'ديّنته',
  'اخذ مني',
  'أخذ مني',
  'استلف مني',
  'تسلف مني',
  'سددت له',
  'سدّدت له',
  'دفعت له',
  'دفعت عنه',
  'رجعت له',
  'حولت له',
  'حوّلت له',
  'ارسلت له',
  'أرسلت له',
  'باقي عليه',
  'عنده',
  'عليه',
  'عند',
];

/// Words that mean he owes (he owes the other).
const _iOwe = [
  'عندي له',
  'علي له',
  'عليّ له',
  'اعطاني',
  'أعطاني',
  'عطاني',
  'سلفني',
  'سلّفني',
  'اقرضني',
  'أقرضني',
  'اخذت منه',
  'أخذت منه',
  'استلفت منه',
  'تسلفت منه',
  'سدد لي',
  'سدّد لي',
  'سدد',
  'سدّد',
  'دفع لي',
  'رجع لي',
  'رجّع لي',
  'حول لي',
  'حوّل لي',
  'ارسل لي',
  'أرسل لي',
  'استلمت منه',
  'وصلني منه',
  'عندي',
];

const _curWords = <String, List<String>>{
  'دولار': ['دولار', 'دولارات', r'$', 'usd', 'دولا'],
  'ريال سعودي': ['ريال سعودي', 'سعودي', 'ر.س', 'sar'],
  'ريال يمني': ['ريال يمني', 'يمني', 'ر.ي', 'yer'],
  'درهم': ['درهم', 'aed'],
  'جنيه': ['جنيه', 'جنيه مصري'],
  'دينار': ['دينار'],
  'يورو': ['يورو', 'eur', '€'],
};

/// Reads the sentence: the person, the amount, which way it goes, the currency and what it was for.
Understood understand(String text, Ledger l) {
  final u = Understood();
  var s = ' ${westDigits(text).replaceAll('\n', ' ')} ';

  // the amount: the first number (1,250.5 or 1250)
  final nm = RegExp(r'(\d[\d,]*(?:\.\d+)?)').firstMatch(s);
  if (nm != null) {
    u.amount = double.tryParse(nm.group(1)!.replaceAll(',', ''));
    s = s.replaceRange(nm.start, nm.end, ' ');
  }
  // «ألف» and «مية» written in words, when no digits were written
  if (u.amount == null) {
    final w = normName(s);
    if (w.contains('الفين')) {
      u.amount = 2000;
    } else if (w.contains('الف')) {
      u.amount = 1000;
    } else if (w.contains('ميتين') || w.contains('مئتين') || w.contains('مائتين')) {
      u.amount = 200;
    } else if (w.contains('مية') || w.contains('مئه') || w.contains('مائه') || w.contains('ميه')) {
      u.amount = 100;
    }
  }

  // the currency: one of his own first, then the known words
  final low = s.toLowerCase();
  String? curHit;
  for (final c in [...l.currencies]..sort((a, b) => b.length.compareTo(a.length))) {
    if (low.contains(c.toLowerCase())) {
      u.cur = c;
      curHit = c;
      break;
    }
  }
  if (u.cur == null) {
    for (final e in _curWords.entries) {
      for (final w in e.value) {
        if (low.contains(w)) {
          u.cur = l.currencies.firstWhere((c) => normName(c) == normName(e.key) || normName(c).contains(normName(w)), orElse: () => e.key);
          curHit = w;
          break;
        }
      }
      if (u.cur != null) break;
    }
  }
  if (curHit != null) s = s.replaceFirst(RegExp(RegExp.escape(curHit), caseSensitive: false), ' ');
  s = s.replaceAll(RegExp(r'\s(ريال|ريالات)\s'), ' ');

  // the person: the longest of his account names written in the sentence
  final ns = normName(s);
  Account? best;
  for (final a in l.accounts) {
    final k = normName(a.name);
    if (k.isEmpty) continue;
    if (' $ns '.contains(' $k ') && (best == null || k.length > normName(best.name).length)) best = a;
  }
  // or the first word of a name (a short «ناصر» for «ناصر اخي»), when only one account starts so
  if (best == null) {
    final words = ns.split(' ').where((w) => w.length > 2).toSet();
    final hits = l.accounts.where((a) {
      final first = normName(a.name).split(' ').first;
      return first.length > 2 && words.contains(first);
    }).toList();
    if (hits.length == 1) best = hits.first;
  }
  var rest = s;
  if (best != null) {
    final full = ' $ns '.contains(' ${normName(best.name)} ');
    rest = _removeLoose(rest, full ? best.name : best.name.trim().split(RegExp(r'\s+')).first);
    u.account = best;
  }

  // which way: the longest phrase found decides (looked for once the name is out of the way)
  final nr = ' ${normName(rest)} ';
  String? dirHit;
  final phrases = [..._toMe.map((w) => (w, kOwedToMe)), ..._iOwe.map((w) => (w, kIOwe))]
    ..sort((a, b) => b.$1.length.compareTo(a.$1.length));
  for (final p in phrases) {
    if (nr.contains(' ${normName(p.$1)} ')) {
      dirHit = p.$1;
      u.dir = p.$2;
      break;
    }
  }

  if (best == null) {
    // a new person: the words after «عند»/«من»/«مع»/«إلى»/«لـ»
    final m = RegExp(r'(?:^|\s)(?:(?:عند|من|مع|إلى|الى)\s+|لـ\s*)([^\s]+(?:\s+(?:اخي|أخي|اخوي|ابو|أبو|ام|أم|بن|ابن)(?:\s+[^\s]+)?)?)').firstMatch(rest);
    final cand = m?.group(1)?.trim();
    if (m != null && cand != null && !['لي', 'له', 'منه', 'عنده', 'عليه'].contains(cand)) {
      u.newName = cand;
      rest = rest.replaceRange(m.start, m.end, ' ');
    } else if (dirHit != null) {
      // or the words written before the phrase of direction: «ناصر عنده 50»
      final at = normName(rest).indexOf(normName(dirHit));
      if (at > 0) {
        final before = normName(rest).substring(0, at).trim().split(' ').where((w) => w.isNotEmpty).toList();
        if (before.isNotEmpty && before.length <= 3) {
          final words = rest.trim().split(RegExp(r'\s+'));
          u.newName = words.take(before.length).join(' ');
          rest = words.skip(before.length).join(' ');
        }
      }
    }
  }
  if (dirHit != null) rest = _removeLoose(rest, dirHit);

  rest = rest.replaceAll(RegExp(r'\s+'), ' ').trim().replaceAll(RegExp(r'^(?:و|حق|مقابل|على|عن)\s+'), '');
  u.note = rest;
  return u;
}

/// Takes a phrase out of a sentence, whichever way its hamzas and taa marbuta were written.
String _removeLoose(String s, String phrase) {
  final words = phrase.trim().split(RegExp(r'\s+'));
  final pat = words.map((w) {
    final b = StringBuffer();
    for (final r in w.runes) {
      final ch = String.fromCharCode(r);
      if ('اأإآ'.contains(ch)) {
        b.write('[اأإآ]');
      } else if ('ةه'.contains(ch)) {
        b.write('[ةه]');
      } else if ('يى'.contains(ch)) {
        b.write('[يى]');
      } else {
        b.write(RegExp.escape(ch));
      }
    }
    return b.toString();
  }).join(r'\s+');
  return s.replaceFirst(RegExp('(?<![^\\s])$pat(?![^\\s])'), ' ');
}

// ───────────────────────── the calculator in the amount box ─────────────────────────

/// Works out «500+250×2» or «(1200-200)/4»; null when it cannot be read.
double? calc(String input) {
  final s = westDigits(input).replaceAll('×', '*').replaceAll('÷', '/').replaceAll('−', '-').replaceAll(',', '').replaceAll(' ', '');
  if (s.isEmpty) return null;
  var i = 0;
  late double? Function() expr;
  double? factor() {
    if (i >= s.length) return null;
    if (s[i] == '+') {
      i++;
      return factor();
    }
    if (s[i] == '-') {
      i++;
      final f = factor();
      return f == null ? null : -f;
    }
    if (s[i] == '(') {
      i++;
      final v = expr();
      if (i < s.length && s[i] == ')') i++;
      return v;
    }
    final st = i;
    while (i < s.length && (RegExp(r'[0-9.]').hasMatch(s[i]))) {
      i++;
    }
    if (st == i) return null;
    var v = double.tryParse(s.substring(st, i));
    if (v != null && i < s.length && s[i] == '%') {
      i++;
      v = v / 100;
    }
    return v;
  }

  double? term() {
    var v = factor();
    while (v != null && i < s.length && (s[i] == '*' || s[i] == '/')) {
      final op = s[i++];
      final r = factor();
      if (r == null) return null;
      if (op == '*') {
        v = v * r;
      } else {
        if (r == 0) return null;
        v = v / r;
      }
    }
    return v;
  }

  expr = () {
    var v = term();
    while (v != null && i < s.length && (s[i] == '+' || s[i] == '-')) {
      final op = s[i++];
      final r = term();
      if (r == null) return null;
      v = op == '+' ? v + r : v - r;
    }
    return v;
  };
  final v = expr();
  if (i != s.length) return null;
  return v;
}

bool hasOperator(String s) => RegExp(r'[+\-×÷*/%(]').hasMatch(s.replaceFirst(RegExp(r'^\s*-'), ''));

// ───────────────────────── what the book says by itself ─────────────────────────

class Insight {
  final String text;
  final String? acc;
  final int kind; // 0 owed to him, 1 he owes, 2 quiet, 3 over the ceiling, 4 reminder
  const Insight(this.text, this.kind, [this.acc]);
}

/// A few short lines about the book: who owes him most, whom he owes most, accounts quiet for long,
/// accounts over their ceiling, reminders that are due.
List<Insight> insights(Ledger l) {
  final out = <Insight>[];
  final now = DateTime.now().millisecondsSinceEpoch;
  Account? topMe, topI;
  double vMe = 0, vI = 0;
  String cMe = '', cI = '';
  var quiet = 0;
  Account? oneQuiet;
  for (final a in l.accounts.where((a) => !a.archived)) {
    for (final e in l.balances(a.id).entries) {
      if (e.value > vMe) {
        vMe = e.value;
        topMe = a;
        cMe = e.key;
      }
      if (-e.value > vI) {
        vI = -e.value;
        topI = a;
        cI = e.key;
      }
    }
    final b = l.mainBalance(a).$2;
    if (b > 0 && now - l.lastMove(a.id) > 60 * 86400000) {
      quiet++;
      oneQuiet = a;
    }
    if (a.limit != null && a.limit! > 0 && (l.balances(a.id)[a.cur] ?? 0) > a.limit!) {
      out.add(Insight('${a.name} تجاوز سقف حسابه (${money(a.limit!)} ${a.cur})', 3, a.id));
    }
  }
  final due = l.reminders.where((r) => !r.done && r.date <= now).length;
  if (due > 0) out.insert(0, Insight(due == 1 ? 'عندك تنبيه حان موعده' : 'عندك $due تنبيهات حان موعدها', 4));
  if (topMe != null) out.add(Insight('أكبر مبلغ لك عند ${topMe.name}: ${money(vMe)} $cMe', 0, topMe.id));
  if (topI != null) out.add(Insight('أكبر مبلغ عليك لـ${topI.name}: ${money(vI)} $cI', 1, topI.id));
  if (quiet == 1 && oneQuiet != null) {
    out.add(Insight('حساب ${oneQuiet.name} لم يتحرك منذ أكثر من شهرين وله رصيد عنده', 2, oneQuiet.id));
  } else if (quiet > 1) {
    out.add(Insight('$quiet حسابات لك فيها مبالغ ولم تتحرك منذ أكثر من شهرين', 2));
  }
  return out;
}
