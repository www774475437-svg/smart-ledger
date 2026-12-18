import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/ai.dart';
import '../services/plus.dart';
import 'kit.dart';
import '../data/smart.dart';
import 'plus_screen.dart' show showPlus, mayWrite, mayAddPerson;

/// «المساعد»: he asks about his book in his own words and gets a short answer: a summary, who is
/// late, where the money went, a polite reminder to send. It reads the book and never changes it.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _talk = <Turn>[];
  final _t = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  bool _busy = false;

  /// What he may ask, in three kinds: about the book, to write in it, and about the app.
  List<(IconData, Color, String, String)> get _ideas => [
        (CupertinoIcons.doc_text_fill, const Color(0xFF007AFF), tr('لخّص دفتري'), tr('ما لك وما عليك، ومن عليه أكثر')),
        (CupertinoIcons.clock_fill, const Color(0xFFFF9500), tr('من الأكثر تأخرًا في السداد؟'), tr('مرتبين بالأقدم حركة')),
        if (Ledger.I.cash.isNotEmpty) (CupertinoIcons.chart_pie_fill, const Color(0xFF34C759), tr('لخّص صرف هذا الشهر'), tr('على ماذا صرفت من الصندوق')),
        (CupertinoIcons.chat_bubble_text_fill, const Color(0xFF30B0C7), tr('اكتب رسالة تذكير مهذبة لأكبر دين'), tr('تنسخها وترسلها لزبونك')),
      ];

  Future<void> _send([String? ready]) async {
    final q = (ready ?? _t.text).trim();
    if (q.isEmpty || _busy) return;
    final left = Ai.I.chatLeft;
    if (left != null && left <= 0) {
      toast(context, tr('انتهت أسئلة اليوم المجانية ({0}). تعود غدًا، والعضو يسأل بلا حد.', [Plus.aiChatFree]), bad: true);
      return;
    }
    setState(() {
      _talk.add(Turn(true, q));
      _t.clear();
      _busy = true;
    });
    _down();
    final a = Ai.I.demo ? null : await Ai.I.chat(_talk);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _talk.add(a ?? Turn(false, tr('تعذّر الجواب الآن. تأكد من الإنترنت وحاول بعد قليل.')));
    });
    _down();
  }

  bool _may(Understood x) => x.ready && (x.account != null || x.choices.isEmpty);

  /// Writes in the book the lines the helper made ready, after he pressed «سجّل».
  Future<void> _save(Turn t) async {
    if (t.state != 0 || !t.entries.every(_may)) return;
    if (!await mayWrite(context) || !mounted) return;
    final l = Ledger.I;
    for (final u in t.entries) {
      var acc = u.account ?? l.findByName(u.name);
      if (acc == null) {
        if (!await mayAddPerson(context) || !mounted) return;
        acc = l.addAccount(u.name);
      }
      final e = l.addEntry(acc: acc.id, amount: u.amount!, dir: u.dir!, cur: u.cur ?? acc.cur, note: u.note);
      Ledger.onNewLine?.call(e);
    }
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() => t.state = 1);
    toast(context, t.entries.length > 1 ? tr('سُجّلت {0} قيود', [t.entries.length]) : tr('سُجّل القيد'));
  }

  Widget _card(Turn t) {
    final dark = isDark(context);
    final muted = mutedOf(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: dark ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, u) in t.entries.indexed) ...[
          if (i > 0) Divider(height: 18, color: muted.withValues(alpha: 0.2)),
          Row(children: [
            NameCircle(u.name.isEmpty ? '؟' : u.name, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.name.isEmpty ? tr('لم أعرف الاسم') : (u.account != null ? u.name : tr('{0} (جديد)', [u.name])), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                if (u.note.isNotEmpty) Text(u.note, style: TextStyle(color: muted, fontSize: 13)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(u.amount == null ? '—' : '${money(u.amount!)} ${curName(u.cur ?? (u.account?.cur ?? Ledger.I.defaultCur))}',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: u.dir == null ? null : (u.dir! > 0 ? kGreen : kRed))),
              Text(u.dir == null ? '—' : (u.dir! > 0 ? tr('عنده لي') : tr('عندي له')), style: TextStyle(color: muted, fontSize: 12.5)),
            ]),
          ]),
          if (t.state == 0 && u.account == null && u.choices.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 8, runSpacing: 6, children: [
                Padding(padding: const EdgeInsets.only(top: 7), child: Text(tr('هل تقصد؟'), style: const TextStyle(fontWeight: FontWeight.w700, color: kGoldDeep, fontSize: 13))),
                for (final a in u.choices)
                  ActionChip(
                    label: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    shape: const StadiumBorder(),
                    onPressed: () => setState(() {
                      u.account = a;
                      u.newName = null;
                    }),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: Text(tr('حساب جديد: {0}', [u.newName ?? ''])),
                  shape: const StadiumBorder(),
                  onPressed: () => setState(() => u.choices = const []),
                ),
              ]),
            ),
        ],
        const SizedBox(height: 12),
        if (t.state == 1)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(CupertinoIcons.checkmark_circle_fill, color: kGreen, size: 20),
            const SizedBox(width: 6),
            Text(tr('سُجّل في الدفتر'), style: const TextStyle(color: kGreen, fontWeight: FontWeight.w700)),
          ])
        else if (t.state == 2)
          Center(child: Text(tr('أُلغي'), style: TextStyle(color: muted, fontWeight: FontWeight.w600)))
        else
          Row(children: [
            Expanded(
              child: SoftButton(
                label: t.entries.length > 1 ? tr('سجّل القيود ({0})', [t.entries.length]) : tr('سجّل الآن'),
                icon: Icons.check_rounded,
                color: kGreen,
                onTap: t.entries.every(_may) ? () => _save(t) : null,
              ),
            ),
            const SizedBox(width: 10),
            SoftButton(label: tr('إلغاء'), soft: true, onTap: () => setState(() => t.state = 2)),
          ]),
        if (t.state == 0 && !t.entries.every((u) => u.ready))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(tr('ينقص القيد اسم أو مبلغ أو اتجاه. اكتبه لي كاملًا.'), style: const TextStyle(color: kGoldDeep, fontWeight: FontWeight.w600, fontSize: 13)),
          ),
      ]),
    );
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
      });

  @override
  void dispose() {
    _t.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final muted = mutedOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([Ai.I, Plus.I]),
      builder: (context, _) {
        final left = Ai.I.chatLeft;
        return Scaffold(
          appBar: AppBar(title: Text(tr('المساعد')), actions: [
            if (left != null)
              Center(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 14),
                  child: GestureDetector(
                    onTap: () => showPlus(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(color: kGold.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                      child: Text(tr('بقي {0} اليوم', [left]), style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ),
                  ),
                ),
              ),
          ]),
          body: Column(children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(_talk.isEmpty ? 0 : 16, 10, _talk.isEmpty ? 0 : 16, 16),
                children: [
                  if (_talk.isEmpty) ...[
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 20, end: 20, top: 6, bottom: 2),
                      child: Text(tr('يجيبك من دفترك، ويسجّل لك القيد، ويشرح لك التطبيق. ولا يُكتب شيء في الدفتر حتى تضغط «سجّل».'),
                          style: TextStyle(color: muted, height: 1.6, fontSize: 14)),
                    ),
                    GroupCard(title: tr('اسأل عن دفترك'), children: [
                      for (final q in _ideas)
                        GroupTile(icon: q.$1, color: q.$2, title: q.$3, subtitle: q.$4, onTap: () => _send(q.$3)),
                    ]),
                    GroupCard(title: tr('سجّل بالكلام'), children: [
                      GroupTile(
                        icon: CupertinoIcons.pencil,
                        color: kGoldDeep,
                        title: tr('أضف عند محمد 600 ريال'),
                        subtitle: tr('اكتب القيد كما تقوله، فيجهّزه لك لتراجعه وتسجّله'),
                        onTap: () {
                          _t.text = '${tr('أضف عند')} ';
                          _t.selection = TextSelection.collapsed(offset: _t.text.length);
                          _focus.requestFocus();
                        },
                      ),
                    ]),
                    GroupCard(title: tr('اسأل عن التطبيق'), children: [
                      GroupTile(
                        icon: CupertinoIcons.paperplane_fill,
                        color: const Color(0xFF5856D6),
                        title: tr('كيف أرسل رسالة تلقائية للزبون؟'),
                        subtitle: tr('يدلّك على الزر ومكانه خطوة خطوة'),
                        onTap: () => _send(tr('كيف أرسل رسالة تلقائية للزبون؟')),
                      ),
                    ]),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 20, end: 20, top: 4),
                      child: Text(tr('ليجيبك، تُرسل خلاصة قصيرة من دفترك مع سؤالك إلى خدمة الذكاء الاصطناعي من Google، ولا تُحفظ المحادثة عندنا.'),
                          style: TextStyle(color: muted, height: 1.6, fontSize: 12)),
                    ),
                  ],
                  for (final t in _talk) ...[
                    if (t.text.isNotEmpty)
                    Align(
                      alignment: t.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                      child: GestureDetector(
                        onLongPress: () {
                          Clipboard.setData(ClipboardData(text: t.text));
                          toast(context, tr('نُسخ'));
                        },
                        child: Container(
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: t.mine ? (dark ? Colors.white : const Color(0xFF1C1C1E)) : (dark ? const Color(0xFF1C1C1E) : Colors.white),
                            borderRadius: BorderRadiusDirectional.only(
                              topStart: const Radius.circular(20),
                              topEnd: const Radius.circular(20),
                              bottomStart: Radius.circular(t.mine ? 20 : 6),
                              bottomEnd: Radius.circular(t.mine ? 6 : 20),
                            ),
                          ),
                          child: SelectableText(t.text, style: TextStyle(color: t.mine ? Colors.white : inkOf(context), fontSize: 15.5, height: 1.6, fontWeight: FontWeight.w500)),
                        ),
                      ),
                    ),
                    if (t.entries.isNotEmpty) _card(t),
                  ],
                  if (_busy)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(color: dark ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 10),
                          Text(tr('يقرأ دفترك…'), style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 6, 12, 8 + MediaQuery.of(context).viewInsets.bottom * 0),
                child: Row(children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: dark ? const Color(0xFF1C1C1E) : Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: dark ? null : const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
                      ),
                      padding: const EdgeInsetsDirectional.only(start: 16, end: 6),
                      child: TextField(
                        controller: _t,
                        focusNode: _focus,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                        decoration: InputDecoration(
                            hintText: tr('اسأل، أو اكتب قيدًا…'),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: dark ? Colors.white : const Color(0xFF1C1C1E),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _busy ? null : () => _send(),
                      child: SizedBox(width: 46, height: 46, child: Icon(CupertinoIcons.arrow_up, color: dark ? Colors.black : Colors.white, size: 22)),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }
}
