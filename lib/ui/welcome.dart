import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'kit.dart';

/// Shows the welcome pages again (from the settings).
Future<void> showWelcome(BuildContext c) =>
    Navigator.of(c).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const WelcomeScreen()));

/// The pages that greet a new owner: what the app does, shown with small pictures of its own screens,
/// and the language chosen at the top.
class WelcomeScreen extends StatefulWidget {
  final bool first;
  const WelcomeScreen({super.key, this.first = false});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pc = PageController();
  int _i = 0;

  void _done() {
    final l = Ledger.I;
    if (widget.first) {
      l.welcomed = true;
      l.savePrefs();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final pages = <(String, String, Widget)>[
      (
        tr('دفتر الحسابات الذكي'),
        'كل حساباتك مع الناس في مكان واحد: ما لك عندهم، وما عليك لهم، بكل العملات.',
        Center(child: ClipRRect(borderRadius: BorderRadius.circular(44), child: Image.asset('assets/images/icon.png', width: 190, height: 190))),
      ),
      (
        'عنده لي، وعندي له',
        'في الأعلى مجموع ما لك وما عليك والصافي، وتحته كل حساب برصيده. والسهم الأخضر لك، والأحمر عليك.',
        const _Phone(child: _MockAccounts()),
      ),
      (
        tr('اكتب كما تتكلم'),
        'من زر المصباح في الأعلى اكتب أو تكلّم: «عند ناصر 50 دولار حق الباقة»، فيفهم الدفتر الاسم والمبلغ والاتجاه، ويسجّله ثم يفتح لك حسابه.',
        const _Phone(child: _MockQuick()),
      ),
      (
        tr('كشف الحساب'),
        'كل حركة بتاريخها والرصيد بعدها، وترسل الكشف بواتساب أو PDF أو إكسل، وتذكّر صاحبك بلطف بما عليه.',
        const _Phone(child: _MockStatement()),
      ),
      (
        'التنبيهات والأقساط',
        'ضع موعدًا للسداد، أو قسّط المبلغ على أشهر، ويذكّرك الدفتر بكل قسط في وقته.',
        const _Phone(child: _MockReminders()),
      ),
    ];
    final last = _i == pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          // the language, at the top
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(children: [
              Builder(
                builder: (bc) => TextButton.icon(
                  onPressed: () async {
                    final v = await showGlassMenuFrom<String>(bc, [for (final x in kLangs) MenuItem(x.$1, x.$2, x.$1 == l.lang ? CupertinoIcons.checkmark_alt : null)]);
                    if (v != null) {
                      l.lang = v;
                      l.savePrefs();
                      setState(() {});
                    }
                  },
                  icon: const Icon(CupertinoIcons.globe, size: 20),
                  label: Text(kLangs.firstWhere((x) => x.$1 == l.lang, orElse: () => kLangs.first).$2),
                ),
              ),
              const Spacer(),
              if (!last) TextButton(onPressed: _done, child: Text(tr('تخطّي'))),
            ]),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pc,
              itemCount: pages.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.fromLTRB(26, 10, 26, 0),
                child: Column(children: [
                  Expanded(child: pages[i].$3),
                  const SizedBox(height: 22),
                  Text(pages[i].$1, textAlign: TextAlign.center, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Text(pages[i].$2, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.75, color: mutedOf(context), fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                ]),
              ),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < pages.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _i ? 22 : 7,
                height: 7,
                decoration: BoxDecoration(color: i == _i ? kGold : mutedOf(context).withValues(alpha: 0.3), borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 14),
            child: SoftButton(
              label: last ? tr('ابدأ') : tr('التالي'),
              icon: last ? CupertinoIcons.checkmark_alt : null,
              onTap: () {
                HapticFeedback.selectionClick();
                if (last) {
                  _done();
                } else {
                  _pc.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
                }
              },
            ),
          ),
        ]),
      ),
    );
  }
}

/// A small phone frame around a picture of one of the app's screens.
class _Phone extends StatelessWidget {
  final Widget child;
  const _Phone({required this.child});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Center(
      child: AspectRatio(
        aspectRatio: 0.62,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF1C1C1E) : const Color(0xFF2A2520),
            borderRadius: BorderRadius.circular(38),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 28, offset: const Offset(0, 12))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(31),
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: IgnorePointer(child: Padding(padding: const EdgeInsets.fromLTRB(12, 22, 12, 12), child: child)),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _card(BuildContext c, Widget child, {EdgeInsets pad = const EdgeInsets.all(10)}) => Container(
      padding: pad,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: Theme.of(c).colorScheme.surface, borderRadius: BorderRadius.circular(16)),
      child: child,
    );

Widget _row(BuildContext c, String name, String amount, bool mine, String sub) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        NameCircle(name, size: 26),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
            Text(sub, style: TextStyle(fontSize: 8.5, color: mutedOf(c))),
          ]),
        ),
        Icon(mine ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded, color: mine ? kGreen : kRed, size: 18),
        Text(amount, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: mine ? kGreen : kRed)),
      ]),
    );

class _MockAccounts extends StatelessWidget {
  const _MockAccounts();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('الحسابات'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(colors: [Color(0xFFFFF8E6), Color(0xFFF6E7C1)]),
            border: Border.all(color: kGold.withValues(alpha: 0.4)),
          ),
          child: Row(children: [
            Expanded(child: Column(children: [Text(tr('عنده لي'), style: const TextStyle(fontSize: 9, color: Color(0xFF6B5A33))), const Text('1,250', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kGreen))])),
            Expanded(child: Column(children: [Text(tr('عندي له'), style: const TextStyle(fontSize: 9, color: Color(0xFF6B5A33))), const Text('3,375', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kRed))])),
          ]),
        ),
        _card(
          context,
          Column(children: [
            _row(context, 'محمد أخي', '1,200', true, '7 قيود • أمس'),
            _row(context, 'صالح أخي', '35', false, '37 قيدًا • اليوم'),
            _row(context, 'ناصر', '500', false, '8 قيود • قبل 3 أيام'),
            _row(context, 'أبو جمعة', '10', true, 'قيد • قبل شهر'),
          ]),
        ),
      ]);
}

class _MockQuick extends StatelessWidget {
  const _MockQuick();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconSquare(CupertinoIcons.lightbulb, size: 26),
          const SizedBox(width: 6),
          Text(tr('اكتب كما تتكلم'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 10),
        _card(
          context,
          Row(children: [
            const Expanded(child: Text('عند ناصر 50 دولار حق الباقة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
            Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle),
              child: const Icon(CupertinoIcons.mic_fill, size: 14, color: Colors.white),
            ),
          ]),
        ),
        _card(
          context,
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final x in [('الحساب', 'ناصر', null), ('المبلغ', '50 دولار', null), ('الاتجاه', 'عنده لي', kGreen), ('التفاصيل', 'حق الباقة', null)])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  SizedBox(width: 54, child: Text(x.$1, style: TextStyle(fontSize: 10, color: mutedOf(context)))),
                  Text(x.$2, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: x.$3)),
                ]),
              ),
          ]),
        ),
        const Spacer(),
        Container(
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: kGreen, borderRadius: BorderRadius.circular(17)),
          child: const Text('سجّل الآن', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
        ),
      ]);
}

class _MockStatement extends StatelessWidget {
  const _MockStatement();
  @override
  Widget build(BuildContext context) {
    Widget line(String d, String note, String amt, bool mine, String run) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Container(
              width: 30,
              padding: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(color: (mine ? kGreen : kRed).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
              child: Text(d, textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: mine ? kGreen : kRed)),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(note, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                Text(run, style: TextStyle(fontSize: 8.5, color: mutedOf(context))),
              ]),
            ),
            Text(amt, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: mine ? kGreen : kRed)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _card(
        context,
        Column(children: [
          const NameCircle('ناصر', size: 34),
          const SizedBox(height: 4),
          const Text('ناصر', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          Text('${tr('عنده لي')} 500', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kGreen)),
        ]),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        for (final i in [CupertinoIcons.chat_bubble_2_fill, CupertinoIcons.doc_text_fill, CupertinoIcons.bell_circle_fill, CupertinoIcons.arrow_right_arrow_left])
          Container(width: 30, height: 30, decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, shape: BoxShape.circle), child: Icon(i, size: 15, color: toneOf(context))),
      ]),
      const SizedBox(height: 8),
      _card(
        context,
        Column(children: [
          line('31', 'حق التلفون', '+500', true, 'الرصيد 500 لك'),
          line('29', 'براج حق الشرايح', '−360', false, 'الرصيد خالص'),
          line('17', 'حق باقة شهر', '+60', true, 'الرصيد 360 لك'),
        ]),
      ),
    ]);
  }
}

class _MockReminders extends StatelessWidget {
  const _MockReminders();
  @override
  Widget build(BuildContext context) {
    Widget r(String name, String sub, Color c) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c, width: 2))),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                Text(sub, style: TextStyle(fontSize: 9, color: c, fontWeight: FontWeight.w700)),
              ]),
            ),
            Text('سُدّد', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: toneOf(context))),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('التنبيهات'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Text(tr('اليوم'), style: TextStyle(fontSize: 10, color: mutedOf(context), fontWeight: FontWeight.w700)),
      _card(context, Column(children: [r('محمد أخي', 'القسط 2 من 6 • 200 دولار', kGoldDeep)])),
      Text(tr('القادمة'), style: TextStyle(fontSize: 10, color: mutedOf(context), fontWeight: FontWeight.w700)),
      _card(
        context,
        Column(children: [
          r('محمد أخي', 'القسط 3 من 6 • 200 دولار', mutedOf(context)),
          r('عند أبو جمعة', 'تحصيل 10 دولار', mutedOf(context)),
        ]),
      ),
    ]);
  }
}
