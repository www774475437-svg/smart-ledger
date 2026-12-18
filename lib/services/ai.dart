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

  /// Lines the helper made ready from what he asked («أضف عند محمد 600»): he sees them and presses «سجّل».
  final List<Understood> entries;

  /// 0: waiting for him; 1: written in the book; 2: he dropped them.
  int state = 0;
  Turn(this.mine, this.text, {this.entries = const []});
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

  /// One line out of the model's answer. The account is the one the model pointed at in [near],
  /// else the one of that very name, else the nearest ones for him to choose from.
  Understood _one(Map<String, dynamic> j, List<Account> near) {
    final l = Ledger.I;
    final u = Understood();
    final amt = j['amount'];
    u.amount = amt is num ? amt.toDouble() : double.tryParse('${amt ?? ''}'.replaceAll(',', ''));
    if ((u.amount ?? 0) <= 0) u.amount = null;
    u.dir = j['dir'] == 'owes_me' ? kOwedToMe : (j['dir'] == 'i_owe' ? kIOwe : null);
    final c = '${j['cur'] ?? ''}'.trim();
    if (c.isNotEmpty) {
      u.cur = l.currencies.firstWhere((x) => normName(x) == normName(c),
          orElse: () => l.currencies.firstWhere((x) => normName(x).contains(normName(c)) || normName(c).contains(normName(x)), orElse: () => ''));
      if (u.cur!.isEmpty) u.cur = null;
    }
    u.note = '${j['note'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    final match = [for (final m in (j['match'] as List? ?? const [])) if (m is num && m >= 0 && m < near.length) near[m.toInt()]];
    if (match.isNotEmpty && (j['sure'] == true || match.length == 1)) {
      u.account = match.first;
    } else if (name.isNotEmpty) {
      final exact = l.findByName(name);
      final fits = nameFits(name, l);
      if (exact != null) {
        u.account = exact;
      } else if (match.isEmpty && fits.where((f) => f.$2 >= 2).length == 1) {
        u.account = fits.firstWhere((f) => f.$2 >= 2).$1;
      } else {
        u.newName = name;
        u.choices = (match.isNotEmpty ? match : [for (final f in fits) f.$1]).take(4).toList();
      }
    }
    return u;
  }

  /// A later line that names nobody is about the one before it, and goes the same way.
  void _carry(List<Understood> out) {
    for (var i = 1; i < out.length; i++) {
      if (out[i].name.isEmpty) {
        out[i].account = out[i - 1].account;
        out[i].newName = out[i - 1].newName;
        out[i].choices = out[i - 1].choices;
      }
      out[i].dir ??= out[i - 1].dir;
    }
  }

  /// Reads what he said with the model: one line, or several when he said several (two amounts, two
  /// currencies, two people). Null when it could not (no tries left, no network, no answer).
  Future<List<Understood>?> understandLine(String text) async {
    _roll();
    final left = smartLeft;
    if (!on || (left != null && left <= 0) || _dayFull) return null;
    final l = Ledger.I;
    final near = _near(text, l);
    final names = [for (var i = 0; i < near.length; i++) '$i: ${near[i].name}'].join('\n');
    final prompt = """You read what a shopkeeper said or typed into his debts book, in any language or dialect (often Arabic). He may say ONE entry or SEVERAL in the same sentence. Work out each entry: who it is about, how much, which way, the currency, and what it was for.

His accounts that may be meant (index: name):
${names.isEmpty ? '(none near this line)' : names}

His currencies: ${l.currencies.join(' | ')} (default: ${l.defaultCur})

Rules:
- Make a SEPARATE entry for every separate amount. Two amounts, or two currencies, or two things paid for, are two entries. NEVER add amounts together, and never add amounts of different currencies. «عند محمد 500 ريال يمني وكذلك اضف عنده 70 دولار حق الشهر» is two entries for محمد: 500 ريال يمني, and 70 دولار with note «حق الشهر».
- Words like وكذلك، وأيضا، وأضف، وعنده، وعليه، كمان، and، also continue with the SAME person and the same direction unless he names another person or says otherwise: repeat the name, match and dir in that entry.
- "name": the person's name exactly as said, without words like عند/من/على/إلى/حساب and without the amount. Keep kinship words if said (أخي أنور). Every word of the person's name belongs here, also a family name said after a kinship word («محمد اخي الزوقري» is the person محمد الزوقري, his brother).
- "match": indexes from the list above that could be this person, best first, at most 4. Names may be said in another order, shortened, with or without kinship or titles, or misspelled. Empty when none fits.
- "sure": true only when exactly one account clearly fits.
- "amount": the number (understand words like خمسمية، ألفين ونص، 5k). null if none.
- "dir": "owes_me" when the person owes the shopkeeper or took something on credit or the shopkeeper paid/gave him (عند، عليه، أخذ، سلفته، أعطيته، دفعت له); "i_owe" when the shopkeeper owes him or the person paid back or gave (عندي له، سدّد، دفع، أعطاني، استلمت منه). null if unclear.
- "cur": one of his currencies if said or implied for THIS amount (\$ means dollar), else null.
- "note": only what THIS amount was for (e.g. حق الغداء), in his own words, WITHOUT any part of the name, the amount, the currency, or direction words. Empty if nothing.

Answer with JSON only, no other text:
{"entries":[{"name":"","match":[],"sure":false,"amount":null,"dir":null,"cur":null,"note":""}]}

What he said: «${text.trim()}»""";
    final raw = await _ask(prompt, heat: 0, most: 800);
    if (raw == null) return null;
    try {
      final a = raw.indexOf('{'), b = raw.lastIndexOf('}');
      if (a < 0 || b <= a) return null;
      final top = jsonDecode(raw.substring(a, b + 1)) as Map<String, dynamic>;
      final list = top['entries'] is List ? (top['entries'] as List) : [top];
      final out = <Understood>[];
      for (final x in list.take(8)) {
        if (x is! Map) continue;
        out.add(_one(Map<String, dynamic>.from(x), near));
      }
      if (out.isEmpty) return null;
      _carry(out);
      smartUsed++;
      _dayAll++;
      Plus.I.used('ai_line');
      await _keep();
      return out;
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

  /// Where things are in the app, for «كيف أفعل كذا؟».
  static const _guide = '''
- Bottom bar: الحسابات، التقارير، التنبيهات، الصندوق، الإعدادات; the + in the middle writes a new entry.
- «اكتب كما تتكلم»: the lightbulb at the top of الحسابات (or a long press on +): he says or types the entry and it is filled in; «افهمها بالذكاء الاصطناعي» there reads harder sentences.
- An account's statement: tap the account in الحسابات. From it he shares the statement or a reminder to the customer (WhatsApp, SMS, PDF, a receipt picture), and «سامح في الباقي» lets go of what is left.
- «الإرسال التلقائي» (a message to the customer by itself at every entry, and a reminder when he is late; it is sent from his own phone, for members): الإعدادات ← ميزات العضوية ← الإرسال التلقائي. There he adds the ready iPhone Shortcut once, then turns it on and chooses WhatsApp or SMS and the customer's number.
- Statement templates, the shop's logo and the app icon: الإعدادات ← ميزات العضوية.
- Due dates and instalments: التنبيهات. Expenses, income, boxes, transfers and budgets: الصندوق. Totals, monthly comparison and exports: التقارير.
- «وضع التاجر» in الإعدادات shows the shop's things; then «محلّي» has the shop's name, payment ways, shop workers and customer notices.
- الإعدادات ← الدفتر: currencies, exchange rate, groups, alerts. المظهر واللغة: light or dark and the language. النسخ الاحتياطي والأمان: backup, restore and the fingerprint lock.
- His account page (the card at the top of الإعدادات): his number, his membership, «محلّ أعمل فيه», and at its end sign out, erase the data and delete the account.
- Membership «عضوية دفتر الحسابات»: the card at the top of الإعدادات.''';

  /// Answers him: about his book, about how to do a thing in the app, or by making ready the entries
  /// he asked to add (he then presses «سجّل»). Null when it could not.
  Future<Turn?> chat(List<Turn> talk) async {
    _roll();
    final left = chatLeft;
    if (!on || (left != null && left <= 0) || _dayFull) return null;
    final l = Ledger.I;
    final lang = kLangs.firstWhere((x) => x.$1 == l.lang, orElse: () => kLangs.first).$2;
    final asked = talk.isEmpty ? '' : talk.last.text;
    final near = _near(asked, l);
    final b = StringBuffer();
    b.writeln('You are the helper inside the app «دفتر الحسابات الذكي» (Smart Ledger), a book of debts and a cashbox. Answer the owner in $lang, briefly and clearly, like a trusted bookkeeper who also knows the app well. Plain text only, no markdown symbols.');
    b.writeln('You do three things:');
    b.writeln('1) Questions about his book: use only the facts in the brief below; when something is not in it, say you do not see it in the book. Give figures with their currency, and never mix currencies. You can summarise, compare, point out who is late or who owes most, suggest what to follow up, and write short polite reminder messages to customers.');
    b.writeln('2) "How do I …?" about the app: answer from the guide below with the exact names of the buttons and the path to them, as short steps. If the guide does not cover it, say so plainly; do not invent buttons.');
    b.writeln('3) When he asks you to ADD or RECORD entries (أضف، سجّل، اكتب، عند فلان كذا، سدّد فلان كذا …): do it. Put ONE line at the very start of your answer, exactly: ENTRIES: {"entries":[{"name":"","match":[],"sure":false,"amount":null,"dir":null,"cur":null,"note":""}]} and after it one short sentence saying what you made ready. The app shows him these entries with a «سجّل» button, so never tell him to go and use another page, and never say you cannot add.');
    b.writeln('   Rules for the entries: a SEPARATE entry for every separate amount or currency, never add amounts together; "name" is the person as said without عند/من/على and without the amount, keeping every word of the name; "match" are indexes from the accounts list below that could be this person, best first, at most 4; "sure" true only when exactly one clearly fits; "dir" is "owes_me" when the person owes him or took on credit or he gave him (عند، عليه، أخذ، أعطيته), "i_owe" when he owes the person or the person paid back (عندي له، سدّد، دفع، أعطاني); "cur" one of his currencies if said for this amount, else null; "note" only what the amount was for. If the amount or the person is missing, ask him for it instead and write no ENTRIES line.');
    b.writeln('\n--- Accounts that may be meant in his last message (index: name) ---');
    b.writeln(near.isEmpty ? '(none)' : [for (var i = 0; i < near.length; i++) '$i: ${near[i].name}'].join('\n'));
    b.writeln('His currencies: ${l.currencies.join(' | ')} (default: ${l.defaultCur})');
    b.writeln('\n--- Guide to the app ---');
    b.writeln(_guide);
    b.writeln('\n--- His book now ---');
    b.writeln(brief());
    b.writeln('--- The talk ---');
    final recent = talk.length > 8 ? talk.sublist(talk.length - 8) : talk;
    for (final t in recent) {
      b.writeln('${t.mine ? 'Owner' : 'Helper'}: ${t.text}${t.state == 1 ? ' [the entries above were written in the book]' : ''}');
    }
    b.writeln('Helper:');
    final r = await _ask(b.toString(), heat: 0.3, most: 1000);
    if (r == null) return null;
    chatUsed++;
    _dayAll++;
    Plus.I.used('ai_chat');
    await _keep();
    var text = r.replaceAll(RegExp(r'^\s*Helper:\s*'), '').replaceAll('**', '').trim();
    var entries = <Understood>[];
    final at = text.indexOf('ENTRIES:');
    if (at >= 0) {
      // the JSON runs from its first brace to the brace that closes it
      final from = text.indexOf('{', at);
      var depth = 0, end = -1;
      for (var i = from; from >= 0 && i < text.length; i++) {
        final ch = text[i];
        if (ch == '{') depth++;
        if (ch == '}' && --depth == 0) {
          end = i;
          break;
        }
      }
      if (end > 0) {
        try {
          final top = jsonDecode(text.substring(from, end + 1)) as Map<String, dynamic>;
          for (final x in (top['entries'] as List? ?? const []).take(8)) {
            if (x is Map) entries.add(_one(Map<String, dynamic>.from(x), near));
          }
          _carry(entries);
          entries = entries.where((u) => u.name.isNotEmpty || u.amount != null).toList();
        } catch (e) {
          debugPrint('ai entries: $e');
        }
        text = (text.substring(0, at) + text.substring(end + 1)).trim();
      } else {
        text = text.substring(0, at).trim();
      }
    }
    return Turn(false, text, entries: entries);
  }
}
