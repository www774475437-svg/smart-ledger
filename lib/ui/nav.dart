import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/tr.dart';
import 'kit.dart';

/// The main bar of the app: a see-through floating pill like the one of «تبيان القرآن».
/// A drop of glass follows the finger along it; when the page is scrolled down it folds into
/// one circle with the open section's mark. The gold circle beside it writes a new line.
class NavBar extends StatefulWidget {
  final int selected;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;
  final VoidCallback onAddLong;
  final bool collapsed;
  final VoidCallback onExpand;
  final int badge;
  const NavBar(
      {super.key,
      required this.selected,
      required this.onTap,
      required this.onAdd,
      required this.onAddLong,
      required this.collapsed,
      required this.onExpand,
      this.badge = 0});

  static List<(IconData, String)> get items => [
        (CupertinoIcons.book_fill, tr('الحسابات')),
        (CupertinoIcons.chart_bar_alt_fill, tr('التقارير')),
        (CupertinoIcons.bell_fill, tr('التنبيهات')),
        (CupertinoIcons.gear_alt_fill, tr('الإعدادات')),
      ];

  @override
  State<NavBar> createState() => _NavBarState();
}

class _NavBarState extends State<NavBar> {
  int? _drag;
  double _dx = 0, _w = 60;
  bool _touch = false;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final idle = dark ? const Color(0xFFEDE7D8) : const Color(0xFF1F1B14);
    final tone = toneOf(context);
    final items = NavBar.items;
    final cur = widget.selected;
    final live = _drag != null;

    Widget glass(Widget child, double r) => Glass(radius: r, tint: 0.8, child: child);

    Widget addCircle({double size = 62}) => Tooltip(
          message: tr('قيد جديد'),
          child: Pulse(
            low: 0.9,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: kGoldDeep.withValues(alpha: 0.38), blurRadius: 18, offset: const Offset(0, 6))],
              ),
              child: Material(
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: Ink(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFE6C878), Color(0xFFB68B32)]),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      widget.onAdd();
                    },
                    onLongPress: () {
                      HapticFeedback.heavyImpact();
                      widget.onAddLong();
                    },
                    child: SizedBox(width: size, height: size, child: const Icon(CupertinoIcons.add, size: 32, color: Colors.white)),
                  ),
                ),
              ),
            ),
          ),
        );

    Widget item(int i) {
      final on = live ? _drag == i : i == cur;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _touch = false;
              _drag = i;
              _dx = (i + 0.5) * _w;
            });
            Future.delayed(const Duration(milliseconds: 380), () {
              if (mounted && !_touch) setState(() => _drag = null);
            });
            widget.onTap(i);
          },
          child: SizedBox.expand(
            child: AnimatedScale(
              scale: on && live ? 1.16 : 1,
              duration: const Duration(milliseconds: 180),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Stack(clipBehavior: Clip.none, children: [
                  Icon(items[i].$1, size: 27, color: on ? tone : idle),
                  if (i == 2 && widget.badge > 0)
                    PositionedDirectional(
                      top: -4,
                      end: -9,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(color: kRed, borderRadius: BorderRadius.circular(10)),
                        child: Text('${widget.badge}', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                ]),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(items[i].$2,
                      maxLines: 1, style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w800 : FontWeight.w700, color: on ? tone : idle)),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    final full = Row(children: [
      Expanded(
        child: SizedBox(
          height: 68,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: glass(const SizedBox.expand(), 34)),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                child: LayoutBuilder(builder: (context, c) {
                  final n = items.length;
                  final w = c.maxWidth / n;
                  _w = w;
                  double pos(double dx) => uiRtl ? c.maxWidth - dx : dx;
                  int at(double dx) => (pos(dx) / w).floor().clamp(0, n - 1);
                  const grow = 18.0;
                  final lw = live ? w + grow : w;
                  final start = live ? (_dx - lw / 2).clamp(-8.0, c.maxWidth - lw + 8.0) : cur * w;
                  return GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (d) => setState(() {
                      _touch = true;
                      _dx = pos(d.localPosition.dx);
                      _drag = at(d.localPosition.dx);
                    }),
                    onHorizontalDragUpdate: (d) {
                      final i = at(d.localPosition.dx);
                      if (i != _drag) HapticFeedback.selectionClick();
                      setState(() {
                        _dx = pos(d.localPosition.dx);
                        _drag = i;
                      });
                    },
                    onHorizontalDragCancel: () => setState(() {
                      _touch = false;
                      _drag = null;
                    }),
                    onHorizontalDragEnd: (_) {
                      final i = _drag;
                      setState(() {
                        _touch = false;
                        _drag = null;
                      });
                      if (i != null && i != cur) widget.onTap(i);
                    },
                    child: Stack(clipBehavior: Clip.none, children: [
                      AnimatedPositionedDirectional(
                        duration: Duration(milliseconds: _touch ? 70 : (live ? 300 : 380)),
                        curve: _touch ? Curves.linear : (live ? Curves.easeOutCubic : Curves.easeOutBack),
                        start: start,
                        top: live ? -9 : 0,
                        bottom: live ? -9 : 0,
                        width: lw,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: live ? 1 : 0),
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOut,
                            builder: (_, t, __) => CustomPaint(painter: _DropPainter(t, dark)),
                          ),
                        ),
                      ),
                      Material(type: MaterialType.transparency, child: Row(children: [for (var i = 0; i < n; i++) item(i)])),
                    ]),
                  );
                }),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(width: 10),
      addCircle(),
    ]);

    final small = SizedBox(
      height: 62,
      child: Row(children: [
        Pulse(
          low: 0.9,
          child: glass(
            InkWell(
              customBorder: const CircleBorder(),
              onTap: widget.onExpand,
              child: SizedBox(width: 56, height: 56, child: Icon(items[cur].$1, size: 26, color: tone)),
            ),
            28,
          ),
        ),
        const Spacer(),
        addCircle(size: 58),
      ]),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        reverseDuration: const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween<double>(begin: 0.86, end: 1).animate(a), alignment: uiRtl ? Alignment.centerRight : Alignment.centerLeft, child: child),
        ),
        child: KeyedSubtree(key: ValueKey<bool>(widget.collapsed), child: widget.collapsed ? small : full),
      ),
    );
  }
}

/// The lens of the bar: at rest a quiet grey pill; under the finger a drop of glass with a thin sheen of colour.
class _DropPainter extends CustomPainter {
  final double t;
  final bool dark;
  const _DropPainter(this.t, this.dark);
  @override
  void paint(Canvas canvas, Size s) {
    final rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2));
    if (t < 1) {
      canvas.drawRRect(rr, Paint()..color = (dark ? Colors.white : Colors.black).withValues(alpha: (dark ? 0.12 : 0.065) * (1 - t)));
    }
    if (t <= 0) return;
    canvas.drawRRect(
        rr.shift(const Offset(0, 5)),
        Paint()
          ..color = Colors.black.withValues(alpha: (dark ? 0.40 : 0.16) * t)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawRRect(
        rr,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [Colors.white.withValues(alpha: 0.30 * t), Colors.white.withValues(alpha: 0.12 * t)]
                : [Colors.white.withValues(alpha: 0.98 * t), Colors.white.withValues(alpha: 0.72 * t)],
          ).createShader(Offset.zero & s));
    canvas.drawRRect(
        rr.deflate(0.9),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..shader = SweepGradient(colors: [
            Colors.white.withValues(alpha: t),
            const Color(0xFF8FD0FF).withValues(alpha: 0.85 * t),
            Colors.white.withValues(alpha: t),
            const Color(0xFFFFB7DA).withValues(alpha: 0.75 * t),
            Colors.white.withValues(alpha: t),
            const Color(0xFFFFE19A).withValues(alpha: 0.85 * t),
            Colors.white.withValues(alpha: t),
          ]).createShader(Offset.zero & s));
    final hi = RRect.fromRectAndRadius(Rect.fromLTWH(s.width * 0.2, 3, s.width * 0.6, s.height * 0.22), Radius.circular(s.height * 0.11));
    canvas.drawRRect(
        hi,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: (dark ? 0.30 : 0.9) * t), Colors.white.withValues(alpha: 0)],
          ).createShader(hi.outerRect));
  }

  @override
  bool shouldRepaint(_DropPainter o) => o.t != t || o.dark != dark;
}
