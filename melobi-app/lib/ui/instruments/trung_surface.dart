import 'dart:math' as math;
import 'package:flutter/painting.dart';

import '../../core/backend.dart';
import '../../core/music/touch_maps.dart';
import 'instrument_surface.dart';

/// Đàn t'rưng: graduated bamboo tubes struck with mallets. The tube hit gives
/// the note, where along the tube it is hit gives the strength.
///
/// The picture (1280x1280, square) stands the instrument upright like a
/// ladder with exactly 11 tubes, the same number as the Max photo
/// `photo.trung.png` (canonical 540x304), where `trungY` gives the tubes
/// steps 0 (longest, lowest) to 10. Here tube 0 is the longest, at the
/// bottom, so the musical order is the same.
///
/// Measured from the picture's alpha channel (tracing each tube's centre line
/// past the rope lashings): per tube from the bottom, the centre-line y at
/// x=700 ([_y700]), its slope ([_slopes]; the tubes fan out a little in the
/// photo's perspective) and its left and right ends ([_left], [_right]; the
/// upper tubes end at the post). A touch takes the tube whose centre line is
/// nearest vertically, anywhere up to half the gap to the next tube, and
/// within 25 px of its ends. Canonical y is the middle of that step's band in
/// `trungY`; canonical x runs along the tube so its middle is canonical 220
/// (velocity 120) and its ends 0 and 440.
class TrungSurface extends InstrumentSurface {
  const TrungSurface();

  @override
  InstrumentId get id => InstrumentId.trung;

  @override
  Size get imageSize => const Size(1280, 1280);

  /// Tube centre-line y at x=700, bottom (longest) to top (shortest).
  static const List<double> _y700 = [
    786, 707, 636, 567, 498, 431, 365, 299, 237, 176, 115,
  ];
  static const List<double> _slopes = [
    0.161, 0.125, 0.086, 0.051, 0.015, -0.024, -0.026, -0.048, -0.071,
    -0.107, -0.117,
  ];
  static const List<double> _left = [
    389, 430, 457, 484, 508, 529, 550, 568, 583, 598, 613,
  ];
  static const List<double> _right = [
    923, 883, 865, 853, 835, 832, 817, 817, 817, 817, 817,
  ];

  /// Half the tube's thickness (for drawing feedback).
  static const List<double> _half = [
    32, 31, 29, 28, 27, 27, 26, 25, 25, 24, 24,
  ];

  static const int tubeCount = 11;

  /// One tube, one step.
  static int stepOf(int tube) => tube;

  static double _cy(int tube, double x) =>
      _y700[tube] + _slopes[tube] * (x - 700);

  /// Middle canonical pixel row of each step's band in [trungY].
  static const List<int> _bandRow = [
    14, 44, 76, 107, 135, 160, 185, 211, 237, 262, 290,
  ];

  /// Marks sit between the two rope lashings, about a third along the tube.
  @override
  List<Offset> get marks => [
        for (var k = 0; k < tubeCount; k++)
          Offset(_left[k] + 0.35 * (_right[k] - _left[k]),
              _cy(k, _left[k] + 0.35 * (_right[k] - _left[k]))),
      ];

  @override
  double get markRadius => 20;

  @override
  Alignment get playerCorner => Alignment.bottomLeft;

  /// Index of the tube under [p], or null.
  int? tubeAt(Offset p) {
    var best = -1;
    var bestD = double.infinity;
    for (var k = 0; k < tubeCount; k++) {
      final d = (p.dy - _cy(k, p.dx)).abs();
      if (d < bestD) {
        bestD = d;
        best = k;
      }
    }
    final k = best;
    // Reach: half the gap to the neighbour on the touch's side; a little
    // more than a tube's own thickness at the two outer tubes.
    final above = p.dy < _cy(k, p.dx);
    final other = above ? k + 1 : k - 1;
    final reach = other < 0 || other >= tubeCount
        ? _half[k] + 18
        : (_cy(k, p.dx) - _cy(other, p.dx)).abs() / 2;
    if (bestD > reach) return null;
    if (p.dx < _left[k] - 25 || p.dx > _right[k] + 25) return null;
    return k;
  }

  @override
  Offset? toCanonical(Offset p) {
    final k = tubeAt(p);
    if (k == null) return null;
    // Strongest at the mark (between the ropes, where a player strikes),
    // softer towards either end.
    final len = _right[k] - _left[k];
    final u = ((p.dx - (_left[k] + 0.35 * len)) / len).clamp(-0.5, 0.5);
    final x = (220 + u * 440) / surfaceWidth;
    final y = (_bandRow[stepOf(k)] + 0.5) / surfaceHeight;
    return Offset(x, y);
  }

  /// The struck tube shakes and rings: a red outline jitters and fades, with
  /// a gold ripple spreading from the mallet.
  @override
  void paintFeedback(Canvas canvas, List<SurfaceHit> hits, double now) {
    for (final h in hits) {
      final age = now - h.time;
      if (age < 0 || age > 0.7) continue;
      final k = tubeAt(h.at);
      if (k == null) continue;
      final fade = math.exp(-age * 4.5);
      final shake = 5 * fade * math.sin(age * 70);
      final l = _left[k], r = _right[k], t = _half[k] + 3;
      final path = Path()
        ..moveTo(l, _cy(k, l) - t + shake)
        ..lineTo(r, _cy(k, r) - t + shake)
        ..lineTo(r, _cy(k, r) + t + shake)
        ..lineTo(l, _cy(k, l) + t + shake)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFB0321E).withValues(alpha: 0.85 * fade),
      );
      canvas.drawPath(
        path,
        Paint()..color = const Color(0xFFE5B62C).withValues(alpha: 0.22 * fade),
      );
      canvas.drawCircle(
        h.at,
        14 + age * 90,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFF2E2216).withValues(alpha: 0.6 * fade),
      );
    }
  }
}
