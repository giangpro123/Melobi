import 'dart:math' as math;
import 'package:flutter/painting.dart';

import '../../core/backend.dart';
import 'instrument_surface.dart';

/// Cồng chiêng: six gongs in two rows. Tap = short ring, hold = longer ring,
/// tap again = stop (that logic is `GongHandler`; here we only pick the gong).
///
/// Max photo `photo.gong.png` (1080x608, canonical = half = 540x304): the
/// zones are the six blue ellipses. Top row (canonical y <= 104), left to
/// right: index 5 (x 147..190), 4 (191..239), 3 (240..302), the gongs getting
/// bigger, lower and thus lower in pitch to the right. Bottom row: index 2
/// (x 160..213), 1 (214..303), 0 (x >= 304, the huge one), again bigger to
/// the right.
///
/// The picture (1280x720) shows the same six gongs, flat on a black ground,
/// in the same arrangement: three small ones on top, three large ones below,
/// each row growing to the right. Measured (picture px, centre / radius):
///   top    5 (356, 159) r112, 4 (602, 157) r112, 3 (854, 157) r110
///   bottom 2 (231, 513) r155, 1 (586, 502) r170, 0 (990, 475) r205
/// The bottom gongs have a boss (the marks sit on it); the top ones do not,
/// so their mark is the face centre.
///
/// A touch anywhere on a gong's face (plus 12% generosity) is converted to a
/// fixed canonical point inside that gong's band of the row FunBuffs, so the
/// right gong rings whatever part of the face was hit.
class GongSurface extends InstrumentSurface {
  const GongSurface();

  @override
  InstrumentId get id => InstrumentId.gong;

  @override
  Size get imageSize => const Size(1280, 720);

  /// Gong index -> picture-pixel centre and radius.
  static const List<Offset> _centre = [
    Offset(990, 475),
    Offset(586, 502),
    Offset(231, 513),
    Offset(854, 157),
    Offset(602, 157),
    Offset(356, 159),
  ];
  static const List<double> _radius = [205, 170, 155, 110, 112, 112];

  /// Gong index -> canonical (x, y) in 540x304: the middle of its FunBuff band
  /// on the right side of [gongRowSplit].
  static const List<Offset> _canon = [
    Offset(420, 200),
    Offset(258, 200),
    Offset(187, 200),
    Offset(271, 52),
    Offset(215, 52),
    Offset(168, 52),
  ];

  /// Boss positions (bottom row) differ a little from the face centres.
  static const List<Offset> _marks = [
    Offset(992, 473),
    Offset(586, 500),
    Offset(227, 513),
    Offset(854, 157),
    Offset(602, 157),
    Offset(356, 159),
  ];

  @override
  List<Offset> get marks => _marks;

  @override
  double get markRadius => 26;

  /// Top right of the picture is empty ground.
  @override
  Alignment get playerCorner => Alignment.topRight;

  /// Which gong (index 0..5) a picture point is on, or null.
  int? gongAt(Offset p) {
    int? best;
    var bestD = 1.0;
    for (var i = 0; i < 6; i++) {
      final d = (p - _centre[i]).distance / (_radius[i] * 1.12);
      if (d <= bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  @override
  Offset? toCanonical(Offset p) {
    final g = gongAt(p);
    if (g == null) return null;
    return Offset(_canon[g].dx / 540, _canon[g].dy / 304);
  }

  /// Rings spreading from the struck gong's boss, fading as they go.
  @override
  void paintFeedback(Canvas canvas, List<SurfaceHit> hits, double now) {
    const life = 1.8;
    for (final h in hits) {
      final age = now - h.time;
      if (age < 0 || age > life) continue;
      final g = gongAt(h.at);
      if (g == null) continue;
      final r = _radius[g];
      final c = _marks[g];
      for (var k = 0; k < 3; k++) {
        final a = age - k * 0.22;
        if (a <= 0) continue;
        final u = (a / (life - 0.4)).clamp(0.0, 1.0);
        final fade = 1 - u;
        canvas.drawCircle(
          c,
          markRadius + r * 0.95 * (1 - math.pow(1 - u, 2)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5 * fade + 1
            ..color = (k == 0
                    ? const Color(0xFFFFC95C)
                    : k == 1
                        ? const Color(0xFFF2735C)
                        : const Color(0xFF4E2E3D))
                .withValues(alpha: 0.8 * fade),
        );
      }
    }
  }
}
