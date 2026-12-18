import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ledger.dart';
import '../data/smart.dart';
import '../l10n/tr.dart';
import 'plus.dart';

/// One turn of the talk with the helper.
class Turn {
  final bool mine;
  final String text;
  const Turn(this.mine, this.text);
}

/// «الذكاء الاصطناعي»: it reads a line said any way («عند أخي أنور ٥٠٠ حق الغداء») when the book's
/// own reading is not sure, and it answers his questions about his book («لخّص دفتري»).
/// Members use it freely; others have a number of tries (70 lines a month, 10 questions a day),
/// which the developer can change. Little is sent: the line with the few names near it, or a short
/// brief of the book with the question.
class Ai extends ChangeNotifier {
  Ai._();
  static final Ai I = Ai._();

  int _month = 0, smartUsed = 0, _day = 0, chatUsed = 0, _dayAll = 0;
  String _good = '';

  /// For the pictures: nothing is asked of the servers.
  bool demo = false;

  Future<void> init() async {
    try {
      final p = await SharedPreferences.getInstance();
      _month = p.getInt('ai_m') ?? 0;
      smartUsed = p.getInt('ai_mc') ?? 0;
      _day = p.getInt('ai_d') ?? 0;
      chatUsed = p.getInt('ai_dc') ?? 0;
      _dayAll = p.getInt('ai_da') ?? 0;
      _good = p.getString('ai_good') ?? '';
    } catch (_) {}
    _roll();
  }

  void _roll() {
    final n = DateTime.now();
    final m = n.year * 100 + n.month, d = m * 100 + n.day;
    if (m != _month) {
      _month = m;
      smartUsed = 0;
    }
    if (d != _day) {
      _day = d;
      chatUsed = 0;
      _dayAll = 0;
    }
  }

  Future<void> _keep() async {
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt('ai_m', _month);
      await p.setInt('ai_mc', smartUsed);
      await p.setInt('ai_d', _day);
      await p.setInt('ai_dc', chatUsed);
      await p.setInt('ai_da', _dayAll);
      await p.setString('ai_good', _good);
    } catch (_) {}
  }

  /// Offered at all: the developer turned it on, and he is in his account.
  /// On the iPhone, the iPad and Android: there the app can prove itself to the server.
  bool get _can => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  bool get on => demo || (_can && Plus.aiOn && FirebaseAuth.instance.currentUser != null);

  /// How many lines he may still have read this month; null for a member (no count shown).
  int? get smartLeft {
    _roll();
    return Plus.I.member ? null : (Plus.aiSmartFree - smartUsed).clamp(0, 1 << 30);
  }

  /// How many questions he may still ask today; null for a member.
  int? get chatLeft {
    _roll();
    return Plus.I.member ? null : (Plus.aiChatFree - chatUsed).clamp(0, 1 << 30);
  }

  /// A member's own day has a wide ceiling too, so that one phone cannot spend everyone's share.
  bool get _dayFull => _dayAll >= Plus.aiMemberDay;

  Future<String?> _ask(String prompt, {double heat = 0.2, int most = 700}) async {
    if (demo) return null;
    final models = [if (_good.isNotEmpty) _good, ...Plus.aiModels.where((m) => m != _good)];
    for (final name in models) {
      try {
        final model = FirebaseAI.googleAI().generativeModel(model: name, generationConfig: GenerationConfig(temperature: heat, maxOutputTokens: most));
        final r = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 40));
        final t = r.text?.trim() ?? '';
        if (t.isEmpty) continue;
        if (_good != name) _good = name;
        return t;
      } catch (e) {
        debugPrint('ai $name: $e');
      }
    }
    return null;
  }

  /// The few accounts whose names share a word (or nearly) with the line: only these are sent.
  List<Account> _near(String text, Ledger l) {
    final seen = <String>{};
    final out = <Account>[];
    final words = normName(text).split(' ').where((w) => w.length > 1).toList();
    for (var n = 3; n >= 1; n--) {
      for (var i = 0; i + n <= words.length; i++) {
        for (final f in nameFits(words.sublist(i, i + n).join(' '), l).take(6)) {
          if (seen.add(f.$1.id)) out.add(f.$1);
        }
      }
    }
    return out.take(25).toList();
  }

  /// Reads the line with the model. Null when it could not (no tries left, no network, no answer).
  Future<Understood?> understandLine(String text) async {
    _roll();
    final left = smartLeft;
    if (!on || (left != null && left <= 0) || _dayFull) return null;
    final l = Ledger.I;
    final near = _near(text, l);
    final names = [for (var i = 0; i < near.length; i++) '$i: ${near[i].name}'].join('\n');
    final prompt = '''You read ONE line that a shopkeeper said or typed into his debts book, in any language or dialect (often Arabic). Work out who it is about, how much, which way, the currency, and what it was for.

His accounts that may be meant (index: name):
${names.isEmpty ? '(none near this line)' : names}

His currencies: ${l.currencies.join(' | ')} (default: ${l.defaultCur})

Rules:
- "name": the person's name exactly as said, without words like عند/من/على/إلى/حساب and without the amount. Keep kinship words if said (أخي أنور).
- "match": indexes from the list above that could be this person, best first, at most 4. Names may be said in another order, shortened, with or without kinship or titles, or misspelled. Empty when none fits.
- "sure": true only when exactly one account clearly fits.
- "amount": the number (understand words like خمسمية، ألفين ونص، 5k). null if none.
- "dir": "owes_me" when the person owes the shopkeeper or took something on credit or the shopkeeper paid/gave him (عند، عليه، أخذ، سلفته، أعطيته، دفعت له); "i_owe" when the shopkeeper owes him or the person paid back or gave (عندي له، سدّد، دفع، أعطاني، استلمت منه). null if unclear.
- "cur": one of his currencies if said or implied (\$ means dollar), else null.
- "note": only what it was for (e.g. حق الغداء), in his own words, WITHOUT the name, the amount, the currency, or direction words. Empty if nothing.

Answer with JSON only, no other text:
{"name":"","match":[],"sure":false,"amount":null,"dir":null,"cur":null,"note":""}

The line: «${text.trim()}»''';
    final raw = await _ask(prompt, heat: 0, most: 300);
    if (raw == null) return null;
    try {
      final a = raw.indexOf('{'), b = raw.lastIndexOf('}');
      if (a < 0 || b <= a) return null;
      final j = jsonDecode(raw.substring(a, b + 1)) as Map<String, dynamic>;
      final u = Understood();
      final amt = j['amount'];
      u.amount = amt is num ? amt.toDouble() : double.tryParse('${amt ?? ''}'.replaceAll(',', ''));
      if ((u.amount ?? 0) <= 0) u.amount = null;
      u.dir = j['dir'] == 'owes_me' ? kOwedToMe : (j['dir'] == 'i_owe' ? kIOwe : null);
      final c = '${j['cur'] ?? ''}'.trim();
      if (c.isNotEmpty) {
        u.cur = l.currencies.firstWhere((x) => normName(x) == normName(c), orElse: () => l.currencies.firstWhere((x) => normName(x).contains(normName(c)) || normName(c).contains(normName(x)), orElse: () => ''));
        if (u.cur!.isEmpty) u.cur = null;
      }
      u.note = '${j['note'] ?? ''}'.trim();
      final name = '${j['name'] ?? ''}'.trim();
      final match = [for (final x in (j['match'] as List? ?? const [])) if (x is num && x >= 0 && x < near.length) near[x.toInt()]];
      if (match.isNotEmpty && (j['sure'] == true || match.length == 1)) {
        u.account = match.first;
      } else if (name.isNotEmpty) {
        final exact = l.findByName(name);
        if (exact != null) {
          u.account = exact;
        } else {
          u.newName = name;
          u.choices = match.take(4).toList();
        }
      }
      smartUsed++;
      _dayAll++;
      Plus.I.used('ai_line');
      await _keep();
      return u;
    } catch (e) {
      debugPrint('ai parse: $e');
      return null;
    }
  }

  /// A short brief of his book for a question: totals, who owes most, who is late, what is due,
  /// this month's box, and the latest lines. Short, so many can ask in the same minute.
  String brief() {
    final l = Ledger.I;
    final now = DateTime.now();
    final b = StringBuffer();
    b.writeln('Today: ${now.year}-${two(now.month)}-${two(now.day)}. Default currency: ${l.defaultCur}.');
    b.writeln('Totals per currency (owed to him / he owes):');
    for (final e in l.totals().entries) {
      b.writeln('- ${e.key}: ${money(e.value.toMe)} / ${money(e.value.iOwe)}');
    }
    final accs = l.accounts.where((a) => !a.archived).toList();
    b.writeln('Accounts: ${accs.length}. Lines: ${l.entries.length}.');
    final withBal = <(Account, String, double, int)>[];
    for (final a in accs) {
      for (final e in l.balances(a.id).entries) {
        if (e.value != 0) withBal.add((a, e.key, e.value, l.lastMove(a.id)));
      }
    }
    withBal.sort((x, y) => y.$3.abs().compareTo(x.$3.abs()));
    b.writeln('Open balances, biggest first (name | + he is owed, - he owes | currency | days since last move):');
    for (final w in withBal.take(40)) {
      final days = now.difference(DateTime.fromMillisecondsSinceEpoch(w.$4)).inDays;
      b.writeln('- ${w.$1.name} | ${w.$3 > 0 ? '+' : '-'}${money(w.$3.abs())} | ${w.$2} | $days');
    }
    if (withBal.length > 40) b.writeln('(${withBal.length - 40} more not shown)');
    final dues = l.reminders.where((r) => !r.done).toList()..sort((x, y) => x.date.compareTo(y.date));
    if (dues.isNotEmpty) {
      b.writeln('Dues (date | name | amount | note):');
      for (final r in dues.take(15)) {
        final d = DateTime.fromMillisecondsSinceEpoch(r.date);
        b.writeln('- ${d.year}-${two(d.month)}-${two(d.day)} | ${l.account(r.acc)?.name ?? ''} | ${r.amount == null ? '' : '${money(r.amount!)} ${r.cur ?? l.defaultCur}'} | ${r.note}');
      }
    }
    final mStart = DateTime(now.year, now.month).millisecondsSinceEpoch;
    final kinds = <String, double>{};
    var inn = 0.0, out = 0.0;
    for (final c in l.cash.where((c) => c.date >= mStart && c.xfer.isEmpty && c.cur == l.defaultCur)) {
      if (c.income) {
        inn += c.amount;
      } else {
        out += c.amount;
        kinds[c.cat] = (kinds[c.cat] ?? 0) + c.amount;
      }
    }
    if (inn > 0 || out > 0) {
      b.writeln('Cashbox this month (${l.defaultCur}): income ${money(inn)}, spent ${money(out)}. Spent by kind: ${(kinds.entries.toList()..sort((x, y) => y.value.compareTo(x.value))).take(8).map((e) => '${e.key} ${money(e.value)}').join(', ')}');
    }
    final last = List.of(l.entries)..sort((x, y) => y.date.compareTo(x.date));
    if (last.isNotEmpty) {
      b.writeln('Latest lines (date | name | + he lent / - he received | currency | note):');
      for (final e in last.take(15)) {
        final d = DateTime.fromMillisecondsSinceEpoch(e.date);
        b.writeln('- ${two(d.month)}-${two(d.day)} | ${l.account(e.acc)?.name ?? ''} | ${e.dir > 0 ? '+' : '-'}${money(e.amount)} | ${e.cur} | ${e.note}');
      }
    }
    return b.toString();
  }

  /// Answers his question about his book. Null when it could not.
  Future<String?> chat(List<Turn> talk) async {
    _roll();
    final left = chatLeft;
    if (!on || (left != null && left <= 0) || _dayFull) return null;
    final lang = kLangs.firstWhere((x) => x.$1 == Ledger.I.lang, orElse: () => kLangs.first).$2;
    final b = StringBuffer();
    b.writeln('You are the helper inside the app «دفتر الحسابات الذكي» (Smart Ledger), a book of debts and a cashbox. Answer the owner in $lang, briefly and clearly, like a trusted bookkeeper. Use only the facts in the brief below; when something is not in it, say you do not see it in the book. Give figures with their currency. You can summarise, compare, point out who is late or who owes most, suggest what to follow up, and write short polite reminder messages to customers. You cannot change the book yourself: when he wants a line written, tell him to use «اكتب كما تتكلم». Plain text only, no markdown symbols.');
    b.writeln('\n--- His book now ---');
    b.writeln(brief());
    b.writeln('--- The talk ---');
    final recent = talk.length > 8 ? talk.sublist(talk.length - 8) : talk;
    for (final t in recent) {
      b.writeln('${t.mine ? 'Owner' : 'Helper'}: ${t.text}');
    }
    b.writeln('Helper:');
    final r = await _ask(b.toString(), heat: 0.4, most: 900);
    if (r == null) return null;
    chatUsed++;
    _dayAll++;
    Plus.I.used('ai_chat');
    await _keep();
    return r.replaceAll(RegExp(r'^\s*Helper:\s*'), '').replaceAll('**', '').trim();
  }
}
