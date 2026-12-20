import 'package:flutter/painting.dart';

import '../../core/backend.dart';
import '../../core/music/touch_maps.dart';
import 'instrument_surface.dart';

/// Sáo trúc: hold a finger hole to blow, slide to another hole to change
/// note, height on the flute sets the breath, lifting the finger stops.
///
/// The picture (1280x720) shows the bamboo flute lying flat, the blowing
/// (embouchure) hole on the left at (256, 368) and seven finger holes on the
/// line y = 371 at x = 503, 590, 677, 765, 852, 941, 1028. The Max photo
/// `photo.sao.png` (1080x608, canonical surface half that) also has seven
/// holes, at photo x 92, 218, 350, 484, 558, 704, 880 (canonical 46, 109,
/// 175, 242, 279, 352, 440), and `saoX` gives them steps 6, 5, 4, 3, 2, 1, 0:
/// high notes on the left. Both pictures lie the same way, so no mirroring:
/// the hole at picture x 503 is step 6 and the one at 1028 is step 0.
///
/// Touch x is snapped to the canonical x of the middle of its hole's zone
/// (zones split halfway between neighbouring holes), so the step is exact
/// whatever the unequal spacing in the Max photo. Touch y maps linearly to a
/// canonical y: picture y 250 -> 60, 500 -> 240. `SaoHandler` turns canonical
/// y 50..260 into breath 1.0..0.15, so a finger on the holes (y 371 -> 147)
/// breathes about 0.61, a finger above the flute blows harder and one below
/// softer. The touch zone is generous (y 230..520, x 455..1090).
class SaoSurface extends InstrumentSurface {
  const SaoSurface();

  @override
  InstrumentId get id => InstrumentId.sao;

  @override
  Size get imageSize => const Size(1280, 720);

  static const Offset blowHole = Offset(256, 368);

  /// Finger holes, step 6 (left) down to step 0 (right).
  static const List<double> _holeX = [503, 590, 677, 765, 852, 941, 1028];
  static const double holeY = 371;

  /// Canonical x in the middle of each zone of `saoX`, same order as [_holeX].
  static const List<double> _canonX = [40, 110, 175, 235, 288, 355, 440];

  @override
  List<Offset> get marks => [for (final x in _holeX) Offset(x, holeY)];

  @override
  double get markRadius => 26;

  @override
  Alignment get playerCorner => Alignment.bottomLeft;

  @override
  Offset? toCanonical(Offset p) {
    if (p.dx < 455 || p.dx > 1090 || p.dy < 230 || p.dy > 520) return null;
    var k = 0;
    while (k < _holeX.length - 1 && p.dx > (_holeX[k] + _holeX[k + 1]) / 2) {
      k++;
    }
    final cy = 60 + (p.dy - 250) / 250 * 180;
    return Offset(
      _canonX[k] / surfaceWidth,
      (cy / surfaceHeight).clamp(0.0, 0.999),
    );
  }

  /// A ring on the covered hole.
  @override
  void paintFeedback(Canvas canvas, List<SurfaceHit> hits, double now) {
    final alive = [
      for (final h in hits)
        if (now - h.time < 1.2) h,
    ];
    if (alive.isEmpty) return;
    final last = alive.last;
    final m = last.mark;
    if (m != null) {
      final age = now - last.time;
      canvas.drawCircle(
        marks[m],
        markRadius + 4 + 10 * age,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = const Color(0xFFB0321E)
              .withValues(alpha: (1 - age / 1.2).clamp(0.0, 1.0) * 0.8),
      );
    }
  }
}
