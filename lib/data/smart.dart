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
    s = s.replaceRange(nm.start, nm.end, ' ¦ ');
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
  if (curHit != null) s = s.replaceFirst(RegExp(RegExp.escape(curHit), caseSensitive: false), ' ¦ ');
  s = s.replaceAll(RegExp(r'\s(ريال|ريالات)\s'), ' ¦ ');

  // the person. First the words written after «عند»، «من»، «مع»، «إلى»، «حساب»…: the whole name, as long
  // as it is (محمد علي قاسم المعزبي), up to what was paid for, the amount or the words of direction.
  var words = s.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  String? marker;
  final run = <String>[];
  var mi = -1;
  for (var i = 0; i < words.length; i++) {
    final w = normName(words[i]);
    if (_markers.contains(w) || (w.startsWith('لـ') && w.length > 2)) {
      mi = i;
      marker = w;
      break;
    }
  }
  if (mi >= 0) {
    var j = mi;
    if (marker!.startsWith('لـ')) {
      words[mi] = words[mi].substring(2);
    } else {
      j = mi + 1;
    }
    while (j < words.length && _fillers.contains(normName(words[j]))) {
      j++;
    }
    final from = j;
    while (j < words.length && run.length < 6) {
      final w = normName(words[j]);
      if (w == '¦' || _stops.contains(w) || _dirWords.contains(w) || RegExp(r'\d').hasMatch(w)) break;
      run.add(words[j]);
      j++;
    }
    if (run.isNotEmpty) {
      words = [...words.take(mi), ...words.skip(j)];
    } else {
      j = from;
    }
  }
  var rest = ' ${words.join(' ')} ';
  if (run.isNotEmpty) {
    final name = run.join(' ');
    final exact = l.findByName(name);
    if (exact != null) {
      u.account = exact;
    } else {
      // one word only («ناصر»): the account that starts with it, when there is just one
      final hits = run.length == 1 ? l.accounts.where((a) => normName(a.name).split(' ').first == normName(name)).toList() : <Account>[];
      if (hits.length == 1) {
        u.account = hits.first;
      } else {
        u.newName = name;
      }
    }
  } else {
    // no such word: the longest of his account names written anywhere in the sentence
    final ns = ' ${normName(rest)} ';
    Account? best;
    for (final a in l.accounts) {
      final k = normName(a.name);
      if (k.isEmpty) continue;
      if (ns.contains(' $k ') && (best == null || k.length > normName(best.name).length)) best = a;
    }
    if (best == null) {
      final ws = ns.split(' ').where((w) => w.length > 2).toSet();
      final hits = l.accounts.where((a) {
        final first = normName(a.name).split(' ').first;
        return first.length > 2 && ws.contains(first);
      }).toList();
      if (hits.length == 1) best = hits.first;
    }
    if (best != null) {
      final full = ns.contains(' ${normName(best.name)} ');
      rest = _removeLoose(rest, full ? best.name : best.name.trim().split(RegExp(r'\s+')).first);
      u.account = best;
    }
  }

  // which way: the longest phrase found decides
  final nr = ' ${normName(rest.replaceAll('¦', ' '))} '.replaceAll(RegExp(r'\s+'), ' ');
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
  // «عند محمد 50»: the word before the name says it
  if (u.dir == null && marker == 'عند') u.dir = kOwedToMe;

  if (u.account == null && u.newName == null && dirHit != null) {
    // the words written before the phrase of direction: «ناصر عنده 50»
    final clean = rest.replaceAll('¦', ' ').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final at = clean.indexWhere((w) => normName(w) == normName(dirHit!.split(' ').first));
    if (at > 0 && at <= 5) {
      final nameWords = clean.take(at).where((w) => !_fillers.contains(normName(w))).toList();
      if (nameWords.isNotEmpty) {
        u.newName = nameWords.join(' ');
        rest = clean.skip(at).join(' ');
      }
    }
  }
  if (dirHit != null) rest = _removeLoose(rest, dirHit);

  // what remains is what it was for
  var noteWords = rest.replaceAll('¦', ' ').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  while (noteWords.isNotEmpty && (_fillers.contains(normName(noteWords.first)) || _lead.contains(normName(noteWords.first)))) {
    noteWords = noteWords.skip(1).toList();
  }
  u.note = noteWords.join(' ');
  return u;
}

/// Words after which a name is written.
const _markers = {'عند', 'من', 'مع', 'الي', 'حساب', 'لحساب', 'للحساب', 'بحساب'};

/// Words of asking that come before a name and are not part of it.
const _fillers = {'اضف', 'ضيف', 'سجل', 'اكتب', 'قيد', 'حط', 'ضع', 'حساب', 'لحساب', 'للحساب', 'الي', 'في'};

/// Words that end a name: what was paid for, and small words.
const _stops = {'حق', 'مقابل', 'ثمن', 'قيمه', 'بسبب', 'عشان', 'لاجل', 'من', 'عند', 'لي', 'له', 'منه', 'عنده', 'عليه', 'و', 'دولار', 'ريال', 'مبلغ', 'باقي', 'سلفه', 'دين', 'قرض', 'كاش', 'نقدا'};

/// The first word of each phrase of direction, which can never be part of a name.
final _dirWords = {for (final w in [..._toMe, ..._iOwe]) normName(w.split(' ').first)}..removeAll({'عند', 'علي'});

/// Small words that open what it was for and are dropped from it.
const _lead = {'و', 'حق', 'مقابل', 'عن', 'الى', 'الي'};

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
