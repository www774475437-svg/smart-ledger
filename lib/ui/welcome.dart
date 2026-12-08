import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'kit.dart';

/// Shows the welcome pages again (from the settings).
Future<void> showWelcome(BuildContext c) =>
    Navigator.of(c).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const WelcomeScreen()));

/// One page of the tour: a picture of one of the app's own screens and a few words about it.
class _Page {
  final String? shot; // the picture's name in assets/shots/<language>/; none for the first page
  final String title;
  final String body;
  final int part; // the pages come in three parts: writing, following up, tools and safety
  const _Page(this.shot, this.title, this.body, [this.part = 0]);
}

/// The names of the parts of the tour, shown small above each page's title.
List<String> get _parts => ['', tr('التسجيل'), tr('المتابعة'), tr('الأدوات والأمان')];

/// The pages that greet a new owner. Each shows a real picture of one screen of the app, taken from
/// the app itself in the chosen language, and says what it does. He goes through all of them with
/// «التالي» to the last one; there is no skipping, so he leaves knowing everything the book can do.
class WelcomeScreen extends StatefulWidget {
  final bool first;
  const WelcomeScreen({super.key, this.first = false});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pc = PageController();
  int _i = 0;

  List<_Page> get _pages => [
        _Page(null, tr('دفتر الحسابات الذكي'), tr('كل حساباتك مع الناس في مكان واحد: ما لك عندهم، وما عليك لهم، بكل العملات.')),
        _Page('accounts', tr('عنده لي، وعندي له'), tr('في الأعلى مجموع ما لك وما عليك والصافي، وتحته كل حساب برصيده. والسهم الأخضر لك، والأحمر عليك.'), 1),
        _Page('quick', tr('اكتب كما تتكلم'),
            tr('من زر المصباح في الأعلى اكتب أو تكلّم: «عند ناصر 50 دولار حق الباقة»، فيفهم الدفتر الاسم والمبلغ والاتجاه، ويسجّله ثم يفتح لك حسابه.'), 1),
        _Page('entry', tr('قيد جديد'),
            tr('من الزر الذهبي في الأسفل: اختر «عنده لي» أو «عندي له»، واكتب المبلغ ولو بعملية مثل 50+25، واختر العملة، وأرفق صورة الإيصال إن شئت.'), 1),
        _Page('statement', tr('كشف الحساب'), tr('كل حركة بتاريخها والرصيد بعدها، وترسل الكشف بواتساب أو PDF أو إكسل، وتذكّر صاحبك بلطف بما عليه.'), 2),
        _Page('reminders', tr('التنبيهات والأقساط'), tr('ضع موعدًا للسداد، أو قسّط المبلغ على أشهر، ويذكّرك الدفتر بكل قسط في وقته.'), 2),
        _Page('reports', tr('التقارير'), tr('مجموع ما لك وما عليك في كل عملة، وحركة كل شهر، وأكبر المبالغ، وتقرير PDF لكل مجموعة أو للدفتر كله.'), 2),
        _Page('rates', tr('سعر صرف اليوم'),
            tr('اعرف مجموع حساباتك كلها بعملة واحدة بسعر اليوم، وحوّل بين العملات بالحاسبة. قيودك المكتوبة لا تتغيّر.'), 3),
        _Page('settings', tr('دفترك في أمان'),
            tr('قفل بالبصمة، ونسخة احتياطية كل يوم تبقى منها آخر 7 أيام، وتختار لغتك والمظهر الليلي كما تحب.'), 3),
      ];

  void _done() {
    final l = Ledger.I;
    if (widget.first) {
      l.welcomed = true;
      l.savePrefs();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _next(int count) {
    HapticFeedback.selectionClick();
    if (_i == count - 1) {
      _done();
    } else {
      _pc.nextPage(duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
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
    final pages = _pages;
    final last = _i == pages.length - 1;
    final muted = mutedOf(context);
    return PopScope(
      canPop: !widget.first,
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            // the language on one side, where he is on the other
            Padding(
              padding: EdgeInsets.fromLTRB(10, 6, widget.first ? 18 : 8, 0),
              child: Row(children: [
                Builder(
                  builder: (bc) => TextButton.icon(
                    onPressed: () async {
                      final v = await showGlassMenuFrom<String>(bc, [for (final x in kLangs) MenuItem(x.$1, x.$2, x.$1 == l.lang ? CupertinoIcons.checkmark_alt : null)]);
                      if (v != null) {
                        l.setLang(v);
                        setState(() {});
                      }
                    },
                    icon: const Icon(CupertinoIcons.globe, size: 19),
                    label: Text(kLangs.firstWhere((x) => x.$1 == l.lang, orElse: () => kLangs.first).$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                const Spacer(),
                Text('${_i + 1} / ${pages.length}', style: TextStyle(color: muted, fontWeight: FontWeight.w700, fontSize: 13.5)),
                // from the settings he may leave at any page; the first time he goes through to the end
                if (!widget.first && !last) ...[
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(tr('تخطّي'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ]),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pc,
                itemCount: pages.length,
                onPageChanged: (i) => setState(() => _i = i),
                itemBuilder: (_, i) => _PageView(page: pages[i], lang: l.lang),
              ),
            ),
            // the dots
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < pages.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  // a wider gap where a new part begins
                  margin: EdgeInsetsDirectional.only(start: i > 0 && pages[i].part != pages[i - 1].part ? 11 : 3, end: 3),
                  width: i == _i ? 20 : 6,
                  height: 6,
                  decoration: BoxDecoration(color: i == _i ? kGold : muted.withValues(alpha: 0.28), borderRadius: BorderRadius.circular(3)),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 14),
              child: SoftButton(
                label: last ? tr('ابدأ') : tr('التالي'),
                icon: last ? CupertinoIcons.checkmark_alt : null,
                onTap: () => _next(pages.length),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _PageView extends StatelessWidget {
  final _Page page;
  final String lang;
  const _PageView({required this.page, required this.lang});

  @override
  Widget build(BuildContext context) {
    final shot = page.shot;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
      child: Column(children: [
        Expanded(
          child: shot == null
              ? Center(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(46),
                      boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.28), blurRadius: 40, offset: const Offset(0, 14))],
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(46), child: Image.asset('assets/images/icon.png', width: 180, height: 180)),
                  ),
                )
              : _Phone(shot: shot, lang: lang),
        ),
        const SizedBox(height: 22),
        if (page.part > 0) ...[
          Text(_parts[page.part].toUpperCase(),
              style: const TextStyle(fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: kGoldDeep)),
          const SizedBox(height: 6),
        ],
        Text(page.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.25)),
        const SizedBox(height: 10),
        SizedBox(
          height: 78,
          child: Text(page.body,
              textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, height: 1.7, color: mutedOf(context), fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 6),
      ]),
    );
  }
}

/// A phone around a picture of one of the app's screens, taken in the chosen language
/// (the English one when that language has none).
class _Phone extends StatelessWidget {
  final String shot;
  final String lang;
  const _Phone({required this.shot, required this.lang});

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    Widget img(String path, Widget fallback) => Image.asset(path,
        fit: BoxFit.cover, alignment: Alignment.topCenter, gaplessPlayback: true, errorBuilder: (_, __, ___) => fallback);
    // a soft gold light behind the phone, like a picture on a page
    return Stack(alignment: Alignment.center, children: [
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(radius: 0.62, colors: [kGold.withValues(alpha: dark ? 0.16 : 0.20), kGold.withValues(alpha: 0)]),
          ),
        ),
      ),
      Center(
      child: AspectRatio(
        aspectRatio: 390 / 844,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF2C2C2E) : const Color(0xFF1F1B16),
            borderRadius: BorderRadius.circular(36),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.5 : 0.18), blurRadius: 30, offset: const Offset(0, 14))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: img('assets/shots/$lang/$shot.webp', img('assets/shots/en/$shot.webp', const SizedBox.expand())),
            ),
          ),
        ),
      ),
      ),
    ]);
  }
}
