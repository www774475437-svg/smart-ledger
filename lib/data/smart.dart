import 'ledger.dart';
import '../l10n/tr.dart';

/// What was understood from a sentence written as one speaks: «عند ناصر 50 دولار حق الباقة».
class Understood {
  Account? account;
  String? newName;
  double? amount;
  int? dir;
  String? cur;
  String note = '';

  /// Several of his accounts fit the name written: he picks one before it is saved.
  List<Account> choices = const [];

  String get name => account?.name ?? newName ?? '';
  bool get ready => name.isNotEmpty && (amount ?? 0) > 0 && dir != null;
}

/// Words that mean he is owed (the other owes him).
const _toMe = [
  'owes me', 'owe me', 'i gave', 'i lent', 'i paid for', 'borrowed from me', 'took from me', 'i sent',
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
  'i owe', 'gave me', 'lent me', 'paid me', 'sent me', 'i borrowed from', 'i took from', 'paid',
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
  'دولار': ['دولار', 'دولارات', 'dollars', 'dollar', r'$', 'usd', 'دولا'],
  'ريال سعودي': ['ريال سعودي', 'سعودي', 'ر.س', 'saudi riyals', 'saudi riyal', 'riyals', 'riyal', 'sar'],
  'ريال يمني': ['ريال يمني', 'يمني', 'ر.ي', 'yemeni rials', 'yemeni rial', 'yer'],
  'درهم': ['درهم', 'dirhams', 'dirham', 'aed'],
  'جنيه': ['جنيه', 'جنيه مصري'],
  'دينار': ['دينار'],
  'يورو': ['يورو', 'euros', 'euro', 'eur', '€'],
};

/// Reads the sentence: the person, the amount, which way it goes, the currency and what it was for.
Understood understand(String text, Ledger l) {
  final u = Understood();
  // marks the keyboard hides in the line (the ones that turn «$500» the right way round inside
  // Arabic) are taken out first: stuck to a word, they kept «عند» and the names from being known
  var s = ' ${westDigits(text).replaceAll(_hidden, '').replaceAll('\n', ' ')} ';
  // «$500» and «500$»: the sign stands apart from the number
  s = s.replaceAllMapped(RegExp(r'([$€£])\s*(\d)'), (m) => '${m[1]} ${m[2]}').replaceAllMapped(RegExp(r'(\d)\s*([$€£])'), (m) => '${m[1]} ${m[2]}');

  // the amount: the first number (1,250.5 or 1250)
  final nm = RegExp(r'(\d[\d,]*(?:\.\d+)?)').firstMatch(s);
  if (nm != null) {
    u.amount = double.tryParse(nm.group(1)!.replaceAll(',', ''));
    s = s.replaceRange(nm.start, nm.end, ' ¦ ');
  }
  // a number said in words («خمسين»، «ألف وخمسمية»), as the phone writes what he speaks
  if (u.amount == null) {
    final w = wordsNumber(s);
    if (w != null) {
      u.amount = w.$1;
      s = s.replaceRange(w.$2, w.$3, ' ¦ ');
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
      // a shorter way of writing a name he has: «محمد المعزبي» for «محمد علي قاسم المعزبي».
      // One such account is taken; several are offered to choose from before saving.
      _pick(u, name, l);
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
    } else if (at == 0) {
      // «I owe Saleh 200», «I gave Nasser 50»: the name comes right after the phrase
      final ws = rest.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      final n = dirHit.split(' ').length;
      final nameWords = <String>[];
      for (final w in ws.skip(n)) {
        final k = normName(w);
        if (w == '¦' || _stops.contains(k) || RegExp(r'\d').hasMatch(k) || nameWords.length == 4) break;
        nameWords.add(w);
      }
      if (nameWords.isNotEmpty) {
        final name = nameWords.join(' ');
        final hit = l.findByName(name);
        if (hit != null) {
          u.account = hit;
        } else {
          _pick(u, name, l);
        }
        rest = [...ws.take(n), ...ws.skip(n + nameWords.length)].join(' ');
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
const _stops = {'for', 'me', 'i', 'to', 'from', 'him', 'dollar', 'dollars', 'حق', 'مقابل', 'ثمن', 'قيمه', 'بسبب', 'عشان', 'لاجل', 'من', 'عند', 'لي', 'له', 'منه', 'عنده', 'عليه', 'و', 'دولار', 'ريال', 'مبلغ', 'باقي', 'سلفه', 'دين', 'قرض', 'كاش', 'نقدا'};

/// The first word of each phrase of direction, which can never be part of a name.
final _dirWords = {for (final w in [..._toMe, ..._iOwe]) normName(w.split(' ').first)}..removeAll({'عند', 'علي'});

/// Small words that open what it was for and are dropped from it.
const _lead = {'for', 'the', 'to', 'and', 'و', 'حق', 'مقابل', 'عن', 'الى', 'الي'};

const _ones = {
  'واحد': 1, 'واحده': 1, 'اثنين': 2, 'اثنان': 2, 'ثنين': 2, 'ثلاث': 3, 'ثلاثه': 3, 'تلاته': 3, 'اربع': 4, 'اربعه': 4,
  'خمس': 5, 'خمسه': 5, 'ست': 6, 'سته': 6, 'سبع': 7, 'سبعه': 7, 'ثمان': 8, 'ثمانيه': 8, 'ثماني': 8, 'تسع': 9, 'تسعه': 9,
  'عشر': 10, 'عشره': 10, 'احدعش': 11, 'حدعش': 11, 'اثنعش': 12, 'اطنعش': 12, 'ثلاثطعش': 13, 'اربعطعش': 14, 'خمسطعش': 15,
  'عشرين': 20, 'عشرون': 20, 'ثلاثين': 30, 'اربعين': 40, 'خمسين': 50, 'ستين': 60, 'سبعين': 70, 'ثمانين': 80, 'تسعين': 90,
  'ميه': 100, 'مية': 100, 'مئه': 100, 'مائه': 100, 'ميتين': 200, 'مئتين': 200, 'مائتين': 200, 'ميتان': 200,
  'ثلاثميه': 300, 'ثلثميه': 300, 'اربعميه': 400, 'خمسميه': 500, 'ستميه': 600, 'سبعميه': 700, 'ثمانميه': 800, 'تسعميه': 900,
  'ثلاثمائه': 300, 'اربعمائه': 400, 'خمسمائه': 500, 'ستمائه': 600, 'سبعمائه': 700, 'ثمانمائه': 800, 'تسعمائه': 900,
  'نص': 0.5, 'نصف': 0.5, 'ربع': 0.25,
};

/// A number said in words: «ألف وخمسمية وخمسين» → 1550. Gives the number and where it was written.
(double, int, int)? wordsNumber(String text) {
  final re = RegExp(r'\S+');
  double total = 0, part = 0;
  int? start;
  var end = 0;
  for (final m in re.allMatches(text)) {
    var w = normName(m.group(0)!);
    if (w.startsWith('و') && w.length > 2 && !_ones.containsKey(w)) w = w.substring(1);
    double? v;
    var thousand = false;
    if (_ones.containsKey(w)) {
      v = _ones[w]!.toDouble();
    } else if (w == 'الف' || w == 'الاف' || w == 'الفين' || w == 'الفان' || w == 'مليون' || w == 'ملايين') {
      thousand = true;
    }
    if (v == null && !thousand) {
      if (start != null) break;
      continue;
    }
    start ??= m.start;
    end = m.end;
    if (thousand) {
      final mult = w.startsWith('مليون') || w.startsWith('ملايين') ? 1000000.0 : 1000.0;
      final n = w == 'الفين' || w == 'الفان' ? 2.0 : (part == 0 ? 1.0 : part);
      total += n * mult;
      part = 0;
    } else {
      part += v!;
    }
  }
  if (start == null) return null;
  final r = total + part;
  return r > 0 ? (r, start, end) : null;
}

/// Marks that are written but not seen: the ones that set the direction of a line, and joiners.
final _hidden = RegExp('[\u200B-\u200F\u202A-\u202E\u2066-\u2069\u061C\uFEFF]');

/// Words of kinship and respect said with a name («أخي أنور»، «الحاج صالح») that he may not have
/// written in the account's name, or wrote on its other side («أنور أخي»).
const _titles = {'اخي', 'اخوي', 'اخونا', 'الاخ', 'اخ', 'عمي', 'العم', 'خالي', 'الخال', 'ابني', 'ولدي', 'الحاج', 'حاج', 'الحج', 'الشيخ', 'شيخ', 'الاستاذ', 'استاذ', 'الدكتور', 'دكتور', 'المهندس', 'مهندس', 'السيد', 'صديقي', 'صاحبي', 'جاري', 'mr', 'brother'};

List<String> _nameWords(String s, {bool bare = false}) {
  final ws = normName(s.replaceAll(_hidden, '')).split(' ').where((w) => w.isNotEmpty).toList();
  if (!bare) return ws;
  final b = ws.where((w) => !_titles.contains(w)).toList();
  return b.isEmpty ? ws : b;
}

bool _near(String a, String b) {
  if (a == b) return true;
  if (a.length < 4 || b.length < 4 || (a.length - b.length).abs() > 1) return false;
  // one letter changed, added or dropped
  var i = 0, j = 0, miss = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    if (++miss > 1) return false;
    if (a.length > b.length) {
      i++;
    } else if (b.length > a.length) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return miss + (a.length - i) + (b.length - j) <= 1;
}

/// How well each of his accounts fits a name as it was said, best first. 3: the same words in any
/// order (with or without «أخي» and the like); 2: every word said is in the name; 1: near it (a
/// letter off, or some of the words).
List<(Account, int)> nameFits(String written, Ledger l) {
  final w = _nameWords(written, bare: true);
  if (w.isEmpty) return const [];
  final out = <(Account, int, int)>[];
  for (final a in l.accounts.where((a) => !a.archived)) {
    final n = _nameWords(a.name, bare: true);
    if (n.isEmpty) continue;
    final pool = List.of(n);
    var exact = 0, near = 0;
    for (final x in w) {
      var i = pool.indexOf(x);
      if (i >= 0) {
        exact++;
        pool.removeAt(i);
        continue;
      }
      i = pool.indexWhere((y) => _near(x, y));
      if (i >= 0) {
        near++;
        pool.removeAt(i);
      }
    }
    final hit = exact + near;
    int score;
    if (exact == w.length && pool.isEmpty) {
      score = 3;
    } else if (exact == w.length) {
      score = 2;
    } else if (hit == w.length || (hit >= 2 && hit >= w.length - 1) || (hit == n.length && hit >= 1 && w.length <= n.length + 1)) {
      score = 1;
    } else if (w.length == 1 && n.length == 1 && near == 1) {
      score = 1;
    } else {
      continue;
    }
    // among equals: the name with the fewest words left over, then the one moved last
    out.add((a, score, pool.length));
  }
  out.sort((x, y) => x.$2 != y.$2 ? y.$2.compareTo(x.$2) : (x.$3 != y.$3 ? x.$3.compareTo(y.$3) : l.lastMove(y.$1.id).compareTo(l.lastMove(x.$1.id))));
  return [for (final o in out) (o.$1, o.$2)];
}

/// Sets whose line it is from the name as said: the one account that fits it well, or the name as
/// a new one with those near it offered («هل تقصد؟») before it is saved.
void _pick(Understood u, String name, Ledger l) {
  final fits = nameFits(name, l);
  final top = fits.where((f) => f.$2 == 3).toList();
  final strong = fits.where((f) => f.$2 >= 2).toList();
  if (top.length == 1) {
    u.account = top.first.$1;
  } else if (top.isEmpty && strong.length == 1) {
    u.account = strong.first.$1;
  } else {
    u.newName = name;
    u.choices = [for (final f in fits.take(5)) f.$1];
  }
}

/// His accounts whose name holds every word written, in the same order: «محمد المعزبي» fits
/// «محمد علي قاسم المعزبي». The first word must be the first word of the name.
List<Account> accountsLike(String written, Ledger l) {
  final ws = normName(written).split(' ').where((w) => w.isNotEmpty).toList();
  if (ws.isEmpty) return const [];
  final out = <Account>[];
  for (final a in l.accounts) {
    final ns = normName(a.name).split(' ').where((w) => w.isNotEmpty).toList();
    if (ns.isEmpty || ns.first != ws.first || ns.length < ws.length) continue;
    var k = 0;
    for (final n in ns) {
      if (k < ws.length && n == ws[k]) k++;
    }
    if (k == ws.length) out.add(a);
  }
  out.sort((a, b) => b.created.compareTo(a.created));
  return out;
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
      out.add(Insight(tr('{0} تجاوز سقف حسابه ({1} {2})', [a.name, money(a.limit!), a.cur]), 3, a.id));
    }
  }
  final due = l.reminders.where((r) => !r.done && r.date <= now).length;
  if (due > 0) out.insert(0, Insight(due == 1 ? tr('عندك تنبيه حان موعده') : tr('عندك {0} تنبيهات حان موعدها', [due]), 4));
  if (topMe != null) out.add(Insight(tr('أكبر مبلغ لك عند {0}: {1} {2}', [topMe.name, money(vMe), cMe]), 0, topMe.id));
  if (topI != null) out.add(Insight(tr('أكبر مبلغ عليك لـ{0}: {1} {2}', [topI.name, money(vI), cI]), 1, topI.id));
  if (quiet == 1 && oneQuiet != null) {
    out.add(Insight(tr('حساب {0} لم يتحرك منذ أكثر من شهرين وله رصيد عنده', [oneQuiet.name]), 2, oneQuiet.id));
  } else if (quiet > 1) {
    out.add(Insight(tr('{0} حسابات لك فيها مبالغ ولم تتحرك منذ أكثر من شهرين', [quiet]), 2));
  }
  return out;
}
