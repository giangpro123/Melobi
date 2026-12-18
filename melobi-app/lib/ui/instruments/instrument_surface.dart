import 'package:flutter/painting.dart';

import '../../core/backend.dart';
import 'bau_surface.dart';
import 'gong_surface.dart';
import 'sao_surface.dart';
import 'tranh_surface.dart';
import 'trong_surface.dart';
import 'trung_surface.dart';

/// One instrument's playing surface: the realistic picture, and how a touch
/// on it becomes a canonical [TouchPoint] for the backend.
///
/// All geometry is in the picture's own pixels ([imageSize]); the screen
/// scales the picture and converts touches back to these pixels before
/// asking [toCanonical]. Canonical x/y are 0..1 in the Max patch's touch
/// surface for this instrument (see `lib/core/music/touch_maps.dart`), so the
/// same zones play the same steps on both backends.
abstract class InstrumentSurface {
  const InstrumentSurface();

  InstrumentId get id;

  /// `assets/art/instrument_<id>.webp`.
  String get image => 'assets/art/instrument_${id.name}.webp';

  /// Pixel size of [image].
  Size get imageSize;

  /// Canonical 0..1 position for a touch at [p] (picture pixels), or null when
  /// the touch is not on the playing part.
  Offset? toCanonical(Offset p);

  /// Where the rod is (bầu only). A touch that starts here bends the pitch.
  Rect? get rodRect => null;

  /// Printed marks on the playing zones (zone centres, picture pixels). They
  /// show a child where to touch.
  List<Offset> get marks => const [];

  /// Radius of a mark, picture pixels.
  double get markRadius => 22;

  /// Where the player character sits, so it covers nothing playable.
  Alignment get playerCorner => Alignment.bottomLeft;

  /// Optional extra drawing while playing (e.g. a vibrating string). Called
  /// every frame while any feedback is alive; [hits] are the recent touches.
  /// The canvas is already scaled to picture pixels.
  void paintFeedback(Canvas canvas, List<SurfaceHit> hits, double now) {}

  static InstrumentSurface of(InstrumentId id) => switch (id) {
        InstrumentId.bau => const BauSurface(),
        InstrumentId.tranh => const TranhSurface(),
        InstrumentId.sao => const SaoSurface(),
        InstrumentId.trung => const TrungSurface(),
        InstrumentId.trong => const TrongSurface(),
        InstrumentId.gong => const GongSurface(),
      };
}

/// A touch that landed on the playing part, for drawing feedback.
class SurfaceHit {
  SurfaceHit(this.at, this.time, {this.mark});

  /// Picture pixels.
  final Offset at;

  /// Seconds (same clock as `now` in [InstrumentSurface.paintFeedback]).
  final double time;

  /// Index into [InstrumentSurface.marks] of the nearest mark, if any.
  final int? mark;
}

/// Until an instrument gets its own geometry: the whole picture is the
/// canonical surface.
abstract class SimpleSurface extends InstrumentSurface {
  const SimpleSurface();

  @override
  Offset? toCanonical(Offset p) {
    final x = p.dx / imageSize.width, y = p.dy / imageSize.height;
    if (x < 0 || x > 1 || y < 0 || y > 1) return null;
    return Offset(x, y);
  }
}
