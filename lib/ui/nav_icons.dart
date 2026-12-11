import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

/// The four marks of the main bar. Each one moves a little when its section is opened:
/// all rise softly and settle back, and each has its own way: the books lean, the bars grow
/// in green, red and yellow, the bell rings, the gear turns.
class NavGlyph extends StatefulWidget {
  final int kind; // 0 books, 1 bars, 2 bell, 3 gear
  final Color color;
  final double size;
  final int bump; // changes each time the section is opened, and then the mark plays
  const NavGlyph({super.key, required this.kind, required this.color, this.size = 27, this.bump = 0});
  @override
  State<NavGlyph> createState() => _NavGlyphState();
}

class _NavGlyphState extends State<NavGlyph> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));

  @override
  void didUpdateWidget(NavGlyph o) {
    super.didUpdateWidget(o);
    if (widget.bump != o.bump && widget.bump != 0) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = _c.value;
        final rise = -s * 0.2 * math.sin(math.pi * Curves.easeOut.transform(t));
        Widget g;
        switch (widget.kind) {
          case 0:
            g = Transform.rotate(angle: math.sin(math.pi * t) * -0.14, child: BooksIcon(size: s, color: widget.color));
            break;
          case 1:
            g = BarsIcon(size: s, color: widget.color, t: t);
            break;
          case 2:
            final a = math.sin(t * math.pi * 5) * 0.42 * (1 - t);
            g = Transform.rotate(alignment: const Alignment(0, -0.8), angle: a, child: Icon(CupertinoIcons.bell_fill, size: s, color: widget.color));
            break;
          case 3:
            g = Transform.scale(scale: 1 + 0.12 * math.sin(math.pi * t), child: Icon(CupertinoIcons.tray_full_fill, size: s, color: widget.color));
            break;
          default:
            g = Transform.rotate(angle: Curves.easeOutBack.transform(t) * math.pi / 3, child: Icon(CupertinoIcons.gear_alt_fill, size: s, color: widget.color));
        }
        return SizedBox(width: s, height: s, child: Transform.translate(offset: Offset(0, rise), child: g));
      },
    );
  }
}

/// A small leaning stack of books, drawn by hand: two standing and one leaning on them.
class BooksIcon extends StatelessWidget {
  final double size;
  final Color color;
  const BooksIcon({super.key, required this.size, required this.color});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _BooksPainter(color));
}

class _BooksPainter extends CustomPainter {
  final Color color;
  const _BooksPainter(this.color);
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 28;
    canvas.saveLayer(Offset.zero & s, Paint());
    final p = Paint()..color = color;
    RRect r(double x, double y, double w, double h, [double rad = 1.6]) => RRect.fromRectAndRadius(Rect.fromLTWH(x * u, y * u, w * u, h * u), Radius.circular(rad * u));
    // the shelf
    canvas.drawRRect(r(1.5, 24, 25, 2.4, 1.2), p);
    // two standing books
    canvas.drawRRect(r(3.5, 5, 6.5, 18, 1.4), p);
    canvas.drawRRect(r(11, 8, 5.5, 15, 1.4), p);
    // one leaning on them
    canvas.save();
    canvas.translate(18.2 * u, 23 * u);
    canvas.rotate(0.3);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, -17 * u, 6 * u, 17 * u), Radius.circular(1.4 * u)), p);
    canvas.restore();
    // the bands on the spines, cut out of the books
    final cut = Paint()..blendMode = BlendMode.clear;
    canvas.drawRect(Rect.fromLTWH(3.5 * u, 9 * u, 6.5 * u, 1.3 * u), cut);
    canvas.drawRect(Rect.fromLTWH(3.5 * u, 18 * u, 6.5 * u, 1.3 * u), cut);
    canvas.drawRect(Rect.fromLTWH(11 * u, 12 * u, 5.5 * u, 1.3 * u), cut);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BooksPainter o) => o.color != color;
}

/// Three bars. When the reports open they grow one after the other, in green, red and yellow,
/// and then take the colour of the bar again.
class BarsIcon extends StatelessWidget {
  final double size;
  final Color color;
  final double t;
  const BarsIcon({super.key, required this.size, required this.color, this.t = 0});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _BarsPainter(color, t));
}

class _BarsPainter extends CustomPainter {
  final Color color;
  final double t;
  const _BarsPainter(this.color, this.t);
  @override
  void paint(Canvas canvas, Size s) {
    const cols = [Color(0xFF34C759), Color(0xFFFF453A), Color(0xFFFFCC00)];
    const hs = [0.5, 0.95, 0.7];
    final w = s.width * 0.22, gap = s.width * 0.11;
    final left = (s.width - (w * 3 + gap * 2)) / 2;
    final mix = t <= 0 ? 0.0 : (t < 0.7 ? 1.0 : (1 - t) / 0.3);
    for (var i = 0; i < 3; i++) {
      final k = t <= 0 ? 1.0 : (0.55 + 0.45 * Curves.easeOutBack.transform(((t * 1.5) - i * 0.18).clamp(0.0, 1.0)));
      final h = s.height * 0.86 * hs[i] * k;
      final rr = RRect.fromRectAndRadius(Rect.fromLTWH(left + i * (w + gap), s.height * 0.93 - h, w, h), Radius.circular(w * 0.38));
      canvas.drawRRect(rr, Paint()..color = Color.lerp(color, cols[i], mix)!);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter o) => o.color != color || o.t != t;
}
