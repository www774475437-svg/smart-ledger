import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import 'kit.dart';

/// Shows the welcome pages again (from the settings).
Future<void> showWelcome(BuildContext c) =>
    Navigator.of(c).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const WelcomeScreen()));

/// The pages that greet a new owner: each says one thing the book does, in a big title whose
/// second line is gold, a short line under it, and a small moving picture drawn by the app itself
/// (so it speaks his language and shows names of his own people). The first time there is no
/// skipping: «متابعة» to the end, then the launch offer, then the book.
class WelcomeScreen extends StatefulWidget {
  final bool first;
  const WelcomeScreen({super.key, this.first = false});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _P {
  final String top, gold, body;
  final Widget Function(Animation<double>) art;
  const _P(this.top, this.gold, this.body, this.art);
}

class _WelcomeScreenState extends State<WelcomeScreen> with TickerProviderStateMixin {
  int _i = 0;
  late final AnimationController _art = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward();
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  List<String> get _names => kDemoNames[Ledger.I.lang] ?? kDemoNames['ar']!;

  List<_P> get _pages => [
        _P(tr('دفتر واحد،'), tr('لكل حساباتك'), tr('ما لك عند الناس وما عليك لهم، بكل العملات، في مكان واحد.'), (a) => _Tiles(a: a)),
        _P(tr('اكتب'), tr('كما تتكلم'), tr('جملة واحدة، فيفهم الدفتر الاسم والمبلغ والاتجاه ويسجّلها وحده.'), (a) => _Speak(a: a, name: _names[2])),
        _P(tr('زبونك يُقرّ'), tr('برابط واحد'), tr('يفتحه بلا تطبيق، فيوافق على كل قيد أو يعترض عليه، ويصلك ردّه في الحال.'),
            (a) => _Confirm(a: a, loop: _loop, name: _names[2])),
        _P(tr('الصندوق:'), tr('أين ذهب مالك؟'), tr('دخلك ومصروفك وخزائنك، ودائرة تريك على ماذا صرفت.'), (a) => _Donut(a: a)),
        _P(tr('وضع التاجر'), tr('وطرق الدفع'), tr('محلّك وبنوكك ومحافظك، فينسخ زبونك رقمك ويدفع لك مباشرة.'), (a) => _Cards(a: a)),
        _P(tr('لا يفوتك'), tr('موعد سداد'), tr('تذكيرات وأقساط في وقتها، ورسالة لزبونك وحدها.'), (a) => _Bells(a: a, loop: _loop, names: _names)),
        _P(tr('دفترك'), tr('في أمان'), tr('محفوظ في حسابك، وقفل بالبصمة، وتسع لغات.'), (a) => _Safe(a: a)),
      ];

  @override
  void dispose() {
    _art.dispose();
    _loop.dispose();
    super.dispose();
  }

  void _go(int i) {
    HapticFeedback.selectionClick();
    setState(() => _i = i);
    _art
      ..reset()
      ..forward();
  }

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
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final pages = _pages;
    final offer = _i >= pages.length;
    final dark = isDark(context);
    final ink = inkOf(context), muted = mutedOf(context);
    return PopScope(
      canPop: !widget.first,
      child: AnimatedTheme(
        data: Theme.of(context),
        child: Scaffold(
          backgroundColor: offer ? const Color(0xFF120D06) : (dark ? const Color(0xFF0E0C09) : Colors.white),
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            child: offer
                ? _Offer(key: const ValueKey('offer'), onStart: _done)
                : SafeArea(
                    key: const ValueKey('pages'),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      // the app's name, his language, and (from the settings only) a way out
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 8, 14, 0),
                        child: Row(children: [
                          ClipRRect(borderRadius: BorderRadius.circular(7), child: Image.asset('assets/images/icon.png', width: 26, height: 26)),
                          const SizedBox(width: 8),
                          Text(tr('دفتر الحسابات الذكي'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ink)),
                          const Spacer(),
                          Builder(
                            builder: (bc) => TextButton.icon(
                              onPressed: () async {
                                final v = await showGlassMenuFrom<String>(
                                    bc, [for (final x in kLangs) MenuItem(x.$1, x.$2, x.$1 == l.lang ? CupertinoIcons.checkmark_alt : null)]);
                                if (v != null) {
                                  l.setLang(v);
                                  setState(() {});
                                }
                              },
                              icon: Icon(CupertinoIcons.globe, size: 18, color: muted),
                              label: Text(kLangs.firstWhere((x) => x.$1 == l.lang, orElse: () => kLangs.first).$2,
                                  style: TextStyle(fontWeight: FontWeight.w700, color: muted)),
                            ),
                          ),
                          if (!widget.first)
                            TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('تخطّي'), style: const TextStyle(fontWeight: FontWeight.w700))),
                        ]),
                      ),
                      Expanded(
                        child: GestureDetector(
                          // a swipe goes on or back, like turning a page
                          onHorizontalDragEnd: (d) {
                            final v = d.primaryVelocity ?? 0;
                            if (v.abs() < 250) return;
                            final forward = uiRtl ? v > 0 : v < 0;
                            if (forward) _go(_i + 1);
                            if (!forward && _i > 0) _go(_i - 1);
                          },
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 420),
                            switchInCurve: Curves.easeOutCubic,
                            transitionBuilder: (c, a) => FadeTransition(
                              opacity: a,
                              child: SlideTransition(position: Tween(begin: const Offset(0, 0.035), end: Offset.zero).animate(a), child: c),
                            ),
                            child: _PageBody(key: ValueKey('p$_i${l.lang}'), page: pages[_i], art: _art),
                          ),
                        ),
                      ),
                      // where he is, then the one button
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (var i = 0; i < pages.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _i ? 18 : 6,
                            height: 6,
                            decoration: BoxDecoration(color: i == _i ? kGold : muted.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(3)),
                          ),
                      ]),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                        child: SizedBox(
                          height: 56,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: dark ? Colors.white : const Color(0xFF14110C),
                              foregroundColor: dark ? Colors.black : Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                              textStyle: const TextStyle(fontFamily: 'Tajawal', fontSize: 17, fontWeight: FontWeight.w800),
                            ),
                            onPressed: () => _go(_i + 1),
                            child: Text(tr('متابعة')),
                          ),
                        ),
                      ),
                    ]),
                  ),
          ),
        ),
      ),
    );
  }
}

class _PageBody extends StatelessWidget {
  final _P page;
  final Animation<double> art;
  const _PageBody({super.key, required this.page, required this.art});
  @override
  Widget build(BuildContext context) {
    final ink = inkOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(page.top, style: TextStyle(fontSize: 31, height: 1.2, fontWeight: FontWeight.w800, color: ink)),
        Text(page.gold, style: const TextStyle(fontSize: 31, height: 1.25, fontWeight: FontWeight.w800, color: kGoldDeep)),
        const SizedBox(height: 10),
        Text(page.body, style: TextStyle(fontSize: 15, height: 1.65, fontWeight: FontWeight.w600, color: mutedOf(context))),
        const SizedBox(height: 18),
        Expanded(child: Center(child: page.art(art))),
      ]),
    );
  }
}

/// A part of the picture comes in at its own moment of the page's time: from [from] to [to].
double _seg(double t, double from, double to) => Curves.easeOutBack.transform(((t - from) / (to - from)).clamp(0.0, 1.0));
double _segSoft(double t, double from, double to) => Curves.easeOutCubic.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

/// A soft rounded tile, tinted with its own colour.
class _Tile extends StatelessWidget {
  final String title, sub;
  final IconData icon;
  final Color color;
  const _Tile(this.title, this.sub, this.icon, this.color);
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: inkOf(context))),
        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: color)),
        const Spacer(),
        Align(
          alignment: AlignmentDirectional.bottomEnd,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: Colors.white, size: 19),
          ),
        ),
      ]),
    );
  }
}

class _Tiles extends StatelessWidget {
  final Animation<double> a;
  const _Tiles({required this.a});
  @override
  Widget build(BuildContext context) {
    final tiles = [
      _Tile(tr('عنده لي'), tr('ما لك'), CupertinoIcons.arrow_down_left, kGreen),
      _Tile(tr('عندي له'), tr('ما عليك'), CupertinoIcons.arrow_up_right, kRed),
      _Tile(tr('كل العملات'), tr('وسعر اليوم'), CupertinoIcons.money_dollar_circle_fill, const Color(0xFF2F6FB5)),
      _Tile(tr('الأقساط'), tr('وتذكيرها'), CupertinoIcons.calendar, const Color(0xFF7C56B8)),
      _Tile(tr('الصندوق'), tr('دخل ومصروف'), CupertinoIcons.chart_pie_fill, const Color(0xFFB9722A)),
      _Tile(tr('وضع التاجر'), tr('محلّك'), CupertinoIcons.bag_fill, kGoldDeep),
    ];
    return AnimatedBuilder(
      animation: a,
      builder: (_, __) => GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.45,
        children: [
          for (var i = 0; i < tiles.length; i++)
            Builder(builder: (_) {
              final t = _seg(a.value, 0.06 * i, 0.06 * i + 0.4);
              return Opacity(opacity: t.clamp(0.0, 1.0), child: Transform.scale(scale: 0.7 + 0.3 * t, child: tiles[i]));
            }),
        ],
      ),
    );
  }
}

class _Speak extends StatelessWidget {
  final Animation<double> a;
  final String name;
  const _Speak({required this.a, required this.name});
  @override
  Widget build(BuildContext context) {
    final line = tr('عند ناصر 50 دولار حق الباقة').replaceAll(tr('ناصر'), name);
    final dark = isDark(context);
    return AnimatedBuilder(
      animation: a,
      builder: (_, __) {
        final t = a.value;
        final shown = (line.characters.length * (t / 0.45).clamp(0.0, 1.0)).round();
        final c1 = _seg(t, 0.5, 0.7), c2 = _seg(t, 0.58, 0.78), c3 = _seg(t, 0.66, 0.86), card = _segSoft(t, 0.8, 1.0);
        Widget chip(String s, Color c, double v) => Opacity(
              opacity: v.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, (1 - v) * -30),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withValues(alpha: 0.4))),
                  child: Text(s, style: TextStyle(color: c, fontWeight: FontWeight.w800)),
                ),
              ),
            );
        return Column(mainAxisSize: MainAxisSize.min, children: [
          // the line, being written
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            decoration: BoxDecoration(
              color: dark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF6F3EC),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: kGold.withValues(alpha: 0.5), width: 1.4),
            ),
            child: Row(children: [
              const Icon(Icons.lightbulb_outline_rounded, color: kGoldDeep),
              const SizedBox(width: 10),
              Expanded(
                child: Text('${line.characters.take(shown)}${t < 0.48 && (t * 20).floor().isEven ? '|' : ''}',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: inkOf(context))),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            chip(name, const Color(0xFF2F6FB5), c1),
            chip(tr('50 دولار'), kGreen, c2),
            chip(tr('حق الباقة'), kGoldDeep, c3),
          ]),
          const SizedBox(height: 16),
          Opacity(
            opacity: card,
            child: Transform.scale(
              scale: 0.92 + 0.08 * card,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF173B2C), Color(0xFF0F271D)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(children: [
                  const Icon(CupertinoIcons.checkmark_seal_fill, color: Color(0xFF7FD9A8)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr('سُجّل في حساب {0}', [name]), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                  Text('+50', style: TextStyle(color: Colors.green.shade200, fontWeight: FontWeight.w800, fontSize: 18)),
                ]),
              ),
            ),
          ),
        ]);
      },
    );
  }
}

class _Confirm extends StatelessWidget {
  final Animation<double> a, loop;
  final String name;
  const _Confirm({required this.a, required this.loop, required this.name});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return AnimatedBuilder(
      animation: Listenable.merge([a, loop]),
      builder: (_, __) {
        final t = a.value;
        final phone = _segSoft(t, 0, 0.35);
        final note = _seg(t, 0.75, 1.0);
        Widget row(String s, String amt, double v) => Opacity(
              opacity: (v * 1.4).clamp(0.0, 1.0),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: dark ? Colors.white.withValues(alpha: 0.05) : Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Icon(v >= 1 ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, size: 18, color: v >= 1 ? kGreen : mutedOf(context)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                  Text(amt, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ]),
              ),
            );
        return Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
          Transform.translate(
            offset: Offset(0, (1 - phone) * 60),
            child: Opacity(
              opacity: phone,
              child: Container(
                width: 230,
                padding: const EdgeInsets.fromLTRB(12, 28, 12, 14),
                decoration: BoxDecoration(
                  color: dark ? const Color(0xFF1C1915) : const Color(0xFFF3F0E8),
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(color: dark ? Colors.white24 : Colors.black12, width: 5),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(tr('بقالة الأمانة'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('550 \$', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 24, color: kGoldDeep)),
                  const SizedBox(height: 8),
                  row(tr('حق الباقة'), '50 \$', _segSoft(t, 0.3, 0.45) + (t > 0.45 ? 0.01 : 0)),
                  row(tr('فاتورة الهاتف'), '300 \$', _segSoft(t, 0.4, 0.55) + (t > 0.55 ? 0.01 : 0)),
                  row(tr('شرائح'), '200 \$', _segSoft(t, 0.5, 0.65) + (t > 0.65 ? 0.01 : 0)),
                  const SizedBox(height: 6),
                  Container(
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: kGreen, borderRadius: BorderRadius.circular(12)),
                    child: Text(tr('موافق على الكل'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ),
          ),
          // the merchant's notice dropping in
          Positioned(
            top: -14 + (1 - note) * -40,
            left: 0,
            right: 0,
            child: Opacity(
              opacity: note.clamp(0.0, 1.0),
              child: Center(
                child: Container(
                  width: 280,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: dark ? const Color(0xFF2A2620) : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 24, offset: const Offset(0, 8))],
                  ),
                  child: Row(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/images/icon.png', width: 34, height: 34)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('دفتر الحسابات الذكي'), style: TextStyle(color: mutedOf(context), fontSize: 11, fontWeight: FontWeight.w700)),
                        Text(tr('{0} أقرّ برصيده ✓', [name]), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      },
    );
  }
}

/// The colours of the kinds of spending, the same in the box and in these pages.
const kSpendColors = [Color(0xFF2E8B63), Color(0xFF2F6FB5), Color(0xFFE2A23B), Color(0xFFD6507F), Color(0xFF7C56B8), Color(0xFF1F8E9A), Color(0xFFB65A3C), Color(0xFF9A9A9A)];

/// A ring of the kinds of spending; [grow] draws it from nothing to whole.
class DonutPainter extends CustomPainter {
  final List<double> parts;
  final List<Color> colors;
  final double grow, width;
  DonutPainter(this.parts, this.colors, {this.grow = 1, this.width = 26});
  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold(0.0, (s, v) => s + v);
    if (total <= 0) return;
    final r = math.min(size.width, size.height) / 2 - width / 2;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: r);
    var start = -math.pi / 2;
    const gap = 0.05;
    for (var i = 0; i < parts.length; i++) {
      final sweep = (parts[i] / total) * 2 * math.pi * grow;
      if (sweep <= gap) {
        start += sweep;
        continue;
      }
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = colors[i % colors.length];
      canvas.drawArc(rect, start + gap / 2, sweep - gap, false, p);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(DonutPainter o) => o.grow != grow || o.parts != parts;
}

class _Donut extends StatelessWidget {
  final Animation<double> a;
  const _Donut({required this.a});
  @override
  Widget build(BuildContext context) {
    final kinds = [(tr('طعام وشراب'), 138.0), (tr('فواتير'), 120.0), (tr('تسوّق'), 64.0), (tr('صحة'), 38.0), (tr('مواصلات'), 30.0)];
    return AnimatedBuilder(
      animation: a,
      builder: (_, __) {
        final g = _segSoft(a.value, 0.05, 0.75);
        return Row(children: [
          SizedBox(
            width: 150,
            height: 150,
            child: CustomPaint(
              painter: DonutPainter([for (final k in kinds) k.$2], kSpendColors, grow: g),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(money(390 * g), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  Text(tr('دولار'), style: TextStyle(color: mutedOf(context), fontSize: 12, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < kinds.length; i++)
                Opacity(
                  opacity: _segSoft(a.value, 0.2 + i * 0.08, 0.45 + i * 0.08),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: kSpendColors[i], borderRadius: BorderRadius.circular(3))),
                      const SizedBox(width: 8),
                      Expanded(child: Text(kinds[i].$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
                      Text(money(kinds[i].$2), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]);
      },
    );
  }
}

class _Cards extends StatelessWidget {
  final Animation<double> a;
  const _Cards({required this.a});
  @override
  Widget build(BuildContext context) {
    final pays = kDemoPays[Ledger.I.lang] ?? kDemoPays['ar']!;
    final colors = [const Color(0xFF1E5546), const Color(0xFF2F6FB5), const Color(0xFFB9722A)];
    return AnimatedBuilder(
      animation: a,
      builder: (_, __) => SizedBox(
        height: 250,
        child: Stack(alignment: Alignment.center, children: [
          for (var i = pays.length - 1; i >= 0; i--)
            Builder(builder: (_) {
              final v = _seg(a.value, 0.08 * i, 0.08 * i + 0.5);
              final spread = _segSoft(a.value, 0.55, 0.95);
              return Transform.translate(
                offset: Offset(0, (1 - v) * 120 + (i - 1) * 64 * spread),
                child: Transform.rotate(
                  angle: (i - 1) * 0.06 * (1 - spread),
                  child: Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: Container(
                      width: 280,
                      height: 104,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [colors[i % 3], Color.lerp(colors[i % 3], Colors.black, 0.35)!]),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8))],
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(pays[i].$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(CupertinoIcons.doc_on_doc, size: 13, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(tr('نسخ'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                            ]),
                          ),
                        ]),
                        const Spacer(),
                        Text(pays[i].$2, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, letterSpacing: 1)),
                      ]),
                    ),
                  ),
                ),
              );
            }),
        ]),
      ),
    );
  }
}

class _Bells extends StatelessWidget {
  final Animation<double> a, loop;
  final List<String> names;
  const _Bells({required this.a, required this.loop, required this.names});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final items = [(names[3], tr('غدًا'), tr('قسط 3 من 6')), (names[0], tr('بعد 4 أيام'), tr('حق الباقة')), (names[4], tr('الأسبوع القادم'), tr('سداد'))];
    return AnimatedBuilder(
      animation: Listenable.merge([a, loop]),
      builder: (_, __) {
        final shake = math.sin(loop.value * math.pi * 16) * 0.18 * (loop.value < 0.2 ? 1 : 0);
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Transform.rotate(
            angle: shake,
            child: Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(color: kGold.withValues(alpha: 0.18), shape: BoxShape.circle),
              child: const Icon(CupertinoIcons.bell_fill, color: kGoldDeep, size: 36),
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < items.length; i++)
            Builder(builder: (_) {
              final v = _segSoft(a.value, 0.15 + i * 0.12, 0.5 + i * 0.12);
              return Opacity(
                opacity: v,
                child: Transform.translate(
                  offset: Offset((1 - v) * (uiRtl ? -40 : 40), 0),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                      color: dark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF6F3EC),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: i == 0 ? kRed : kGold, shape: BoxShape.circle)),
                      const SizedBox(width: 10),
                      Expanded(child: Text('${items[i].$1} · ${items[i].$3}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
                      Text(items[i].$2, style: TextStyle(color: i == 0 ? kRed : mutedOf(context), fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ]),
                  ),
                ),
              );
            }),
        ]);
      },
    );
  }
}

class _Safe extends StatelessWidget {
  final Animation<double> a;
  const _Safe({required this.a});
  @override
  Widget build(BuildContext context) {
    final rows = [
      (CupertinoIcons.cloud_fill, tr('محفوظ في حسابك'), tr('ويعود كاملًا على أي جوال'), const Color(0xFF2F6FB5)),
      (Icons.fingerprint_rounded, tr('قفل بالبصمة'), tr('لا يفتحه غيرك'), kGreen),
      (CupertinoIcons.globe, tr('تسع لغات'), 'العربية · English · اردو · हिन्दी · 中文', const Color(0xFF7C56B8)),
    ];
    return AnimatedBuilder(
      animation: a,
      builder: (_, __) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < rows.length; i++)
          Builder(builder: (_) {
            final v = _seg(a.value, 0.1 + i * 0.12, 0.5 + i * 0.12);
            return Opacity(
              opacity: v.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.85 + 0.15 * v,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: rows[i].$4.withValues(alpha: isDark(context) ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: rows[i].$4, borderRadius: BorderRadius.circular(13)),
                      child: Icon(rows[i].$1, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(rows[i].$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                        Text(rows[i].$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600, fontSize: 12.5)),
                      ]),
                    ),
                  ]),
                ),
              ),
            );
          }),
      ]),
    );
  }
}

/// The last page, dark and gold: the launch offer, what comes with it, and «ابدأ».
class _Offer extends StatefulWidget {
  final VoidCallback onStart;
  const _Offer({super.key, required this.onStart});
  @override
  State<_Offer> createState() => _OfferState();
}

class _OfferState extends State<_Offer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFF0CF78);
    final items = [
      (CupertinoIcons.link, tr('إقرار الزبون برابط'), tr('يوافق على كل قيد أو يعترض، ويصلك ردّه')),
      (CupertinoIcons.paperplane_fill, tr('رسالة لزبونك وحدها'), tr('مع كل قيد، أو تذكيرًا إذا تأخر')),
      (CupertinoIcons.doc_richtext, tr('كشوف بقوالب جاهزة'), tr('وشعار محلّك عليها')),
      (CupertinoIcons.chart_pie_fill, tr('الصندوق والتقارير'), tr('دخلك ومصروفك وأين ذهب المال')),
      (CupertinoIcons.bag_fill, tr('وضع التاجر وطرق الدفع'), tr('بنوكك ومحافظك أمام زبونك')),
    ];
    return SafeArea(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(9), child: Image.asset('assets/images/icon.png', width: 34, height: 34)),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(8)),
                child: Text(tr('عرض الإطلاق'), style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
            ]),
            const SizedBox(height: 16),
            Text(tr('شهر كامل بكل الميزات'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.25)),
            Text(tr('مجانًا لكل تاجر جديد'), style: const TextStyle(color: gold, fontSize: 28, fontWeight: FontWeight.w800, height: 1.3)),
            const SizedBox(height: 22),
            Expanded(
              child: ListView(padding: EdgeInsets.zero, children: [
                for (var i = 0; i < items.length; i++)
                  Opacity(
                    opacity: _segSoft(_c.value, 0.1 + i * 0.1, 0.5 + i * 0.1),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(items[i].$1, color: gold, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(items[i].$2, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5)),
                            const SizedBox(height: 2),
                            Text(items[i].$3, style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w600, fontSize: 13, height: 1.5)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
              ]),
            ),
            SizedBox(
              height: 56,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  textStyle: const TextStyle(fontFamily: 'Tajawal', fontSize: 17, fontWeight: FontWeight.w800),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  widget.onStart();
                },
                child: Text(tr('ابدأ')),
              ),
            ),
            const SizedBox(height: 8),
            Text(tr('بلا بطاقة ولا التزام. وما تكتبه يبقى لك دائمًا.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
