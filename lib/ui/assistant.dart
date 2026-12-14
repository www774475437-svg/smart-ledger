import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/ai.dart';
import '../services/plus.dart';
import 'kit.dart';
import 'plus_screen.dart' show showPlus;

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
  bool _busy = false;

  List<String> get _ideas => [
        tr('لخّص دفتري'),
        tr('من الأكثر تأخرًا في السداد؟'),
        if (Ledger.I.cash.isNotEmpty) tr('لخّص صرف هذا الشهر'),
        tr('من أطالبه أولًا؟'),
        tr('اكتب رسالة تذكير مهذبة لأكبر دين'),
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
      _talk.add(Turn(false, a ?? tr('تعذّر الجواب الآن. تأكد من الإنترنت وحاول بعد قليل.')));
    });
    _down();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
      });

  @override
  void dispose() {
    _t.dispose();
    _scroll.dispose();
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
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                children: [
                  if (_talk.isEmpty) ...[
                    const SizedBox(height: 18),
                    const Center(child: IconSquare(CupertinoIcons.lightbulb_fill, size: 64, color: Color(0xFFAF52DE))),
                    const SizedBox(height: 14),
                    Text(tr('اسأل عن دفترك'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(tr('يلخّص لك الدفتر، ويخبرك من تأخر ومن تطالبه أولًا، ويكتب لك رسالة التذكير. يقرأ دفترك ولا يغيّر فيه شيئًا.'),
                        textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.65, fontSize: 14)),
                    const SizedBox(height: 18),
                    for (final q in _ideas)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: dark ? const Color(0xFF1C1C1E) : Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _send(q),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              child: Row(children: [
                                Expanded(child: Text(q, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5))),
                                Icon(uiRtl ? CupertinoIcons.arrow_up_left : CupertinoIcons.arrow_up_right, size: 17, color: muted),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Text(tr('ليجيبك، تُرسل خلاصة قصيرة من دفترك مع سؤالك إلى خدمة الذكاء الاصطناعي من Google، ولا تُحفظ المحادثة عندنا.'),
                        textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.6, fontSize: 12)),
                  ],
                  for (final t in _talk)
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
                            color: t.mine ? const Color(0xFF007AFF) : (dark ? const Color(0xFF1C1C1E) : Colors.white),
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
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                        decoration: InputDecoration(
                            hintText: tr('اسأل عن دفترك…'),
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
                    color: const Color(0xFF007AFF),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _busy ? null : () => _send(),
                      child: const SizedBox(width: 46, height: 46, child: Icon(CupertinoIcons.arrow_up, color: Colors.white, size: 22)),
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
