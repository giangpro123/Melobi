import 'dart:math' as math;
import 'package:flutter/painting.dart';

import '../../core/backend.dart';
import '../../core/music/touch_maps.dart';
import 'instrument_surface.dart';

/// Đàn bầu: one string. Touching a harmonic point along it plucks that note
/// (the real player touches the node with the edge of the hand); dragging the
/// rod up or down bends the pitch.
///
/// The picture (1280x720) lies the same way as the Max photo `photo.bau.png`
/// (1080x608): bridge on the left, rod and gourd on the right. The string
/// runs from (150, 490) to the gourd at (1120, 452) here, and from x 130 to
/// 945 in the Max photo, whose canonical surface is half its pixel size; the
/// bầu zones use the left [bauWidth] (460) canonical pixels.
class BauSurface extends InstrumentSurface {
  const BauSurface();

  @override
  InstrumentId get id => InstrumentId.bau;

  @override
  Size get imageSize => const Size(1280, 720);

  static const Offset stringStart = Offset(150, 490);
  static const Offset stringEnd = Offset(1120, 452);

  /// Picture x -> Max photo x.
  static double _maxX(double x) => 130 + (x - 150) * (815 / 970);

  /// Max photo x -> picture x.
  static double _ourX(double mx) => 150 + (mx - 130) * (970 / 815);

  static double stringY(double x) =>
      stringStart.dy +
      (x - stringStart.dx) *
          (stringEnd.dy - stringStart.dy) /
          (stringEnd.dx - stringStart.dx);

  /// Centres of the seven zones (the circles of `photo.bau.png`).
  static const List<double> _maxMarks = [215, 320, 425, 528, 632, 736, 838];

  @override
  List<Offset> get marks => [
        for (final mx in _maxMarks)
          Offset(_ourX(mx), stringY(_ourX(mx))),
      ];

  @override
  double get markRadius => 24;

  @override
  Rect get rodRect => const Rect.fromLTRB(1080, 30, 1280, 540);

  @override
  Alignment get playerCorner => Alignment.topLeft;

  @override
  Offset? toCanonical(Offset p) {
    // The string zone: along the string, generously above it (where a hand
    // comes down) and a little below.
    if (p.dx < stringStart.dx - 40 || p.dx > stringEnd.dx - 30) return null;
    final sy = stringY(p.dx);
    if (p.dy < sy - 230 || p.dy > sy + 70) return null;
    final x = (_maxX(p.dx) / 2 / bauWidth).clamp(0.0, 0.999);
    return Offset(x, 0.5);
  }

  /// A plucked string: a decaying standing wave around the touched point.
  @override
  void paintFeedback(Canvas canvas, List<SurfaceHit> hits, double now) {
    final alive = [
      for (final h in hits)
        if (now - h.time < 0.9) h,
    ];
    if (alive.isEmpty) return;
    final len = stringEnd.dx - stringStart.dx;
    final path = Path()..moveTo(stringStart.dx, stringStart.dy);
    const n = 80;
    for (var i = 1; i <= n; i++) {
      final u = i / n;
      final x = stringStart.dx + u * len;
      var d = 0.0;
      for (final h in alive) {
        final age = now - h.time;
        final node = ((h.at.dx - stringStart.dx) / len).clamp(0.05, 0.95);
        // Shape: peaks at the touched node, zero at both ends.
        final shape = u < node ? u / node : (1 - u) / (1 - node);
        d += 9 * shape * math.exp(-age * 5) * math.sin(age * 90);
      }
      path.lineTo(x, stringY(x) + d);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xCC2E2216),
    );
  }
}
