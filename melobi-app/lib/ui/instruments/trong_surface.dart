import 'dart:math' as math;
import 'package:flutter/painting.dart';

import '../../core/backend.dart';
import '../../core/music/touch_maps.dart';
import 'instrument_surface.dart';

/// Where on the drum a touch landed.
enum TrongZone { leftCentre, leftRim, bodyLeft, bodyRight, rightRim, rightCentre }

/// Trống cơm: a barrel drum with a head at each end (rice paste on the heads)
/// and a lacquered shell between them.
///
/// In the Max photo `photo.trong.png` (1080x608; canonical = half) the drum
/// lies with its left head at x < 246, the shell from 246 to 824 (split in
/// two at 536) and the right head at x > 824 (the solid blue ellipses are the
/// heads). The dashed inner ellipses and the middle band (canonical y 110..205)
/// are the head centres: a centre strike is deep, a rim strike bright. On the
/// shell the band makes no difference. `trongStep` gives: left head centre 0,
/// left head rim 1, left shell 1, right shell 3, right head rim 3, right head
/// centre 2.
///
/// The app picture (1280x720) shows the drum from the right, so the right head
/// is a face-on ellipse (outer ring about x 1005..1215, y 195..610, centre
/// about (1110, 400), with the black rice-paste patch at about (1157, 403)),
/// while the left head is only a sliver (x 65..150). The shell runs from 150
/// to 1005 and is split in two at x 578. The head centre is the paste ellipse
/// (generously enlarged) on the right and the middle y band 250..430 on the
/// left sliver; everything else on a head is rim.
class TrongSurface extends InstrumentSurface {
  const TrongSurface();

  @override
  InstrumentId get id => InstrumentId.trong;

  @override
  Size get imageSize => const Size(1280, 720);

  static const double _leftHeadEnd = 150;
  static const double _rightHeadStart = 1005;
  static const double _bodySplit = 578;
  static const Offset _pasteCentre = Offset(1155, 403);
  static const double _pasteRx = 62, _pasteRy = 135;

  /// The playable drum, generously around the picture of it.
  static const Rect _drum = Rect.fromLTRB(45, 115, 1235, 635);

  /// The zone under [p], or null off the drum.
  TrongZone? zoneAt(Offset p) {
    if (!_drum.contains(p)) return null;
    if (p.dx < _leftHeadEnd) {
      return p.dy > 250 && p.dy < 430
          ? TrongZone.leftCentre
          : TrongZone.leftRim;
    }
    if (p.dx < _rightHeadStart) {
      return p.dx < _bodySplit ? TrongZone.bodyLeft : TrongZone.bodyRight;
    }
    final u = (p.dx - _pasteCentre.dx) / _pasteRx;
    final v = (p.dy - _pasteCentre.dy) / _pasteRy;
    return u * u + v * v <= 1 ? TrongZone.rightCentre : TrongZone.rightRim;
  }

  /// Canonical pixel (column, centre?) for each zone, as the Max patch would
  /// receive it: columns start at 0, 123, 268, 412; centre is y 110..205.
  static (int, int) _cell(TrongZone z) => switch (z) {
        TrongZone.leftCentre => (30, 157),
        TrongZone.leftRim => (30, 50),
        TrongZone.bodyLeft => (195, 157),
        TrongZone.bodyRight => (340, 157),
        TrongZone.rightRim => (480, 50),
        TrongZone.rightCentre => (480, 157),
      };

  @override
  Offset? toCanonical(Offset p) {
    final z = zoneAt(p);
    if (z == null) return null;
    final (x, y) = _cell(z);
    return Offset((x + 0.5) / surfaceWidth, (y + 0.5) / surfaceHeight);
  }

  /// One per zone, in [TrongZone] order.
  @override
  List<Offset> get marks => const [
        Offset(108, 340), // left head centre
        Offset(118, 205), // left head rim
        Offset(365, 350), // left shell
        Offset(790, 350), // right shell
        Offset(1062, 400), // right head rim
        Offset(1155, 403), // right head centre (paste)
      ];

  @override
  double get markRadius => 24;

  /// Below the drum, left of its lower edge.
  @override
  Alignment get playerCorner => Alignment.bottomLeft;

  /// The struck place rings like a skin: expanding ripples, and the struck
  /// head flashes.
  @override
  void paintFeedback(Canvas canvas, List<SurfaceHit> hits, double now) {
    for (final h in hits) {
      final age = now - h.time;
      if (age < 0 || age > 0.8) continue;
      final t = age / 0.8;
      final fade = 1 - t;
      final zone = zoneAt(h.at);
      if (zone == TrongZone.rightCentre || zone == TrongZone.rightRim) {
        canvas.drawOval(
          Rect.fromCenter(
              center: const Offset(1110, 402), width: 210, height: 415),
          Paint()..color = const Color(0xFFE5B62C).withValues(alpha: 0.25 * fade),
        );
      } else if (zone == TrongZone.leftCentre || zone == TrongZone.leftRim) {
        canvas.drawOval(
          Rect.fromCenter(
              center: const Offset(108, 330), width: 90, height: 350),
          Paint()..color = const Color(0xFFE5B62C).withValues(alpha: 0.25 * fade),
        );
      }
      final deep = zone == TrongZone.leftCentre ||
          zone == TrongZone.rightCentre ||
          zone == TrongZone.bodyLeft ||
          zone == TrongZone.bodyRight;
      for (var i = 0; i < 3; i++) {
        final r = (14 + 150 * math.max(0.0, t - i * 0.12)) * (deep ? 1.0 : 0.7);
        if (r <= 14) continue;
        canvas.drawOval(
          Rect.fromCenter(center: h.at, width: r * 2, height: r * 1.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5 - 2.5 * t
            ..color = (i == 0
                    ? const Color(0xFFB0321E)
                    : const Color(0xFF2E2216))
                .withValues(alpha: 0.8 * fade),
        );
      }
    }
  }
}
