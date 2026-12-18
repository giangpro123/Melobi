import 'dart:math' as math;
import 'package:flutter/painting.dart';

import '../../core/backend.dart';
import '../../core/music/touch_maps.dart';
import 'instrument_surface.dart';

/// Đàn tranh: sixteen strings; a touch plucks the string under the finger and
/// a swipe across the strings is a glissando (one note per string crossed).
///
/// The picture (1280x720) shows the soundboard from above, strings running
/// left to right. Measured on it: sixteen strings, the first (top) one at
/// y 204 at the pegs (x 110) and y 220 at the far bridge (x 1150), the last
/// (bottom) one at y 526 and y 518; so the spacing is 21.5 px at the pegs and
/// 19.9 px at the far end. The movable bridges run in a diagonal from (270,
/// 215) to (1003, 509), so the marks sit right of all of them, at x 1070,
/// where every string is free to pluck.
///
/// The Max photo `photo.tranh.png` (1080x608, canonical surface half that:
/// 540x304) has the same order: its top string is the lowest note. The
/// canonical y that [tranhY] turns into string step k is the middle of that
/// step's band (45..59 -> 52, 59..72 -> 65.5, ... 243..260 -> 251.5), so a
/// touch is snapped to its nearest string and sent as that string's band
/// centre. The touch zone is generous: any x between the pegs and the right
/// edge, and up to a string spacing above the first and below the last string.
class TranhSurface extends InstrumentSurface {
  const TranhSurface();

  @override
  InstrumentId get id => InstrumentId.tranh;

  @override
  Size get imageSize => const Size(1280, 720);

  static const int strings = 16;
  static const double leftX = 110, rightX = 1150;
  static const double _top0 = 204, _top1 = 220;
  static const double _gap0 = 21.47, _gap1 = 19.87;

  /// x where the marks are drawn.
  static const double markX = 1070;

  static double _t(double x) => ((x - leftX) / (rightX - leftX)).clamp(0.0, 1.0);

  /// y of string [k] (0 = top, lowest note) at picture x.
  static double stringY(int k, double x) {
    final t = _t(x);
    return _top0 + (_top1 - _top0) * t + k * (_gap0 + (_gap1 - _gap0) * t);
  }

  /// Fractional string index under a point (0 = top string centre).
  static double stringAt(Offset p) {
    final t = _t(p.dx);
    final top = _top0 + (_top1 - _top0) * t;
    final gap = _gap0 + (_gap1 - _gap0) * t;
    return (p.dy - top) / gap;
  }

  /// Canonical y (Max surface pixels) at the middle of string [k]'s band in
  /// [tranhY].
  static const List<double> _canonY = [
    52, 65.5, 78.5, 91.5, 104.5, 118, 131.5, 144.5, 157.5, 170.5, 184, 197.5,
    210.5, 223.5, 236.5, 251.5, //
  ];

  @override
  List<Offset> get marks =>
      [for (var k = 0; k < strings; k++) Offset(markX, stringY(k, markX))];

  @override
  double get markRadius => 13;

  @override
  Alignment get playerCorner => Alignment.bottomLeft;

  @override
  Offset? toCanonical(Offset p) {
    if (p.dx < leftX - 20 || p.dx > rightX + 50) return null;
    final f = stringAt(p);
    if (f < -1 || f > strings) return null;
    final k = f.round().clamp(0, strings - 1);
    return Offset(
      (p.dx / imageSize.width).clamp(0.0, 1.0),
      _canonY[k] / surfaceHeight,
    );
  }

  /// Plucked strings shimmer: a decaying standing wave on every string a
  /// recent touch landed on, with a warm glow under the string.
  @override
  void paintFeedback(Canvas canvas, List<SurfaceHit> hits, double now) {
    final ages = <int, double>{};
    for (final h in hits) {
      final age = now - h.time;
      if (age < 0 || age > 0.8) continue;
      final k = stringAt(h.at).round().clamp(0, strings - 1);
      final prev = ages[k];
      if (prev == null || age < prev) ages[k] = age;
    }
    for (final e in ages.entries) {
      final k = e.key, age = e.value;
      final decay = math.exp(-age * 5);
      final path = Path();
      const n = 60;
      for (var i = 0; i <= n; i++) {
        final u = i / n;
        final x = leftX + 20 + u * (rightX - leftX - 20);
        final d = 6 * math.sin(u * math.pi) * decay * math.sin(age * 100 + u * 4);
        if (i == 0) {
          path.moveTo(x, stringY(k, x) + d);
        } else {
          path.lineTo(x, stringY(k, x) + d);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFFC95C).withValues(alpha: 0.55 * decay),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFF4E2E3D).withValues(alpha: 0.5 + 0.4 * decay),
      );
      canvas.drawCircle(
        Offset(markX, stringY(k, markX)),
        10 * decay + 4,
        Paint()..color = const Color(0xFFF2735C).withValues(alpha: 0.8 * decay),
      );
    }
  }
}
