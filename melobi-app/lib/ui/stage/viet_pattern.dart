import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A faint Vietnamese background pattern: bronze-drum suns (from the
/// Đông Sơn drums) on a staggered grid, with rows of water waves
/// (sóng nước) between them. Drawn in code so it stays sharp on any screen.
class VietPattern extends StatelessWidget {
  const VietPattern({super.key, required this.color, required this.child});

  /// Line colour; keep it very light (around 8% alpha).
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _VietPatternPainter(color), child: child);
}

class _VietPatternPainter extends CustomPainter {
  _VietPatternPainter(this.color);
  final Color color;

  static const double _cell = 150;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = color;

    for (var row = 0; row * _cell < size.height + _cell; row++) {
      final y = row * _cell;
      final shift = row.isOdd ? _cell / 2 : 0.0;
      for (var x = -_cell + shift; x < size.width + _cell; x += _cell) {
        _sun(canvas, Offset(x, y), line, fill);
      }
      _waves(canvas, y + _cell / 2, size.width, line);
    }
  }

  /// A bronze-drum sun: a star with 12 points inside two rings.
  void _sun(Canvas canvas, Offset c, Paint line, Paint fill) {
    const rays = 12;
    final star = Path();
    for (var i = 0; i < rays * 2; i++) {
      final r = i.isEven ? 26.0 : 9.0;
      final a = i * math.pi / rays;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, fill);
    canvas.drawCircle(c, 33, line);
    canvas.drawCircle(c, 42, line);
    // A ring of small dots between the rings, like the drum's bands.
    for (var i = 0; i < 16; i++) {
      final a = i * 2 * math.pi / 16;
      canvas.drawCircle(
        c + Offset(math.cos(a) * 37.5, math.sin(a) * 37.5),
        1.6,
        fill,
      );
    }
  }

  /// A short row of overlapping wave crests.
  void _waves(Canvas canvas, double y, double width, Paint line) {
    const w = 30.0;
    for (var band = 0; band < 2; band++) {
      final path = Path();
      final yy = y + band * 9;
      final start = band * w / 2 - w;
      path.moveTo(start, yy);
      for (var x = start; x < width + w; x += w) {
        path.arcToPoint(
          Offset(x + w, yy),
          radius: const Radius.circular(w / 2),
          clockwise: true,
        );
      }
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(_VietPatternPainter old) => old.color != color;
}
