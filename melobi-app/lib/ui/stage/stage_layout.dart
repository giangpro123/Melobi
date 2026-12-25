import 'dart:math' as math;
import 'package:flutter/painting.dart';

import '../../core/backend.dart';

/// Where everything on the stage screen goes, for one screen size.
///
/// The backdrop is a wide painting of a water-puppet pavilion (thủy đình) on a
/// lotus pond with a wooden deck in front (`assets/art/stage/backdrop.webp`,
/// 1536x656; the deck's top edge is at y 550). It covers the stage band,
/// anchored to its bottom edge so the deck is always whole; only sky is
/// cropped. All
/// stage positions are taken from known points of that print, so players
/// stand on the floor at every aspect ratio.
class StageLayout {
  StageLayout(this.size, {this.insets = EdgeInsets.zero}) {
    final w = size.width, h = size.height;
    stageHeight = h * 0.66;
    final s = math.max(w / plateWidth, stageHeight / plateHeight);
    plateScale = s;
    plateRect = Rect.fromLTWH(
      (w - plateWidth * s) / 2,
      stageHeight - plateHeight * s,
      plateWidth * s,
      plateHeight * s,
    );
    floorY = _py(_feetOnFloor);

    // Stage: three spots each side of the seal.
    final left = math.max(_px(_floorLeft), insets.left + 8);
    final right = math.min(_px(_floorRight), w - insets.right - 8);
    final seal0 = math.min(h * 0.30, (right - left) * 0.2);
    final side = ((right - left) - seal0 * 1.3) / 2;
    stageSpacing = side / 3;
    const maxAspect = 0.96; // widest player sprite (width / height)
    stagePlayerHeight = math.min(h * 0.34, stageSpacing * 1.5 / maxAspect);
    sealDiameter = math.max(seal0, 72.0);
    sealCenter = Offset(w / 2, floorY - sealDiameter * 0.42);
    for (var i = 0; i < stageOrder.length; i++) {
      final x = i < 3
          ? left + stageSpacing * (i + 0.5)
          : right - stageSpacing * (stageOrder.length - i - 0.5);
      _stageX[stageOrder[i]] = x;
    }

    // Waiting row: six fixed spots below the stage, the mascot at
    // the right.
    mascotHeight = h * 0.30;
    final rowLeft = insets.left + w * 0.06;
    final rowRight = w - insets.right - mascotHeight * 0.78 - w * 0.03;
    waitSpacing = (rowRight - rowLeft) / InstrumentId.values.length;
    waitFeetY = h - math.max(insets.bottom, h * 0.035);
    waitPlayerHeight = math.min(
      math.min(h * 0.33, waitFeetY - stageHeight + h * 0.06),
      waitSpacing * 1.3 / maxAspect,
    );
    for (final id in InstrumentId.values) {
      _waitX[id] = rowLeft + waitSpacing * (id.index + 0.5);
    }

    // The logo: top centre above the pavilion, kept clear of the seal. On wide
    // screens the roof reaches up there and hides the dark letters, so the logo
    // gets smaller and moves into the open sky to the right of it.
    final logoH = math.min(
      w * 0.10,
      math.max(36.0, sealCenter.dy - sealDiameter / 2 - insets.top - 10),
    );
    final top = insets.top + 6;
    if (top + logoH <= _py(_roofTop)) {
      final logoW = logoH * _logoAspect;
      scrollRect = Rect.fromLTWH((w - logoW) / 2, top, logoW, logoH);
    } else {
      final small = math.max(36.0, logoH * 0.66);
      scrollRect = Rect.fromLTWH(
        _px(_skyLeft),
        top + 6,
        small * _logoAspect,
        small,
      );
    }
  }

  /// Size of the backdrop print in pixels.
  static const double plateWidth = 1536, plateHeight = 656;
  static const double _feetOnFloor = 614; // y where players stand, on the deck
  static const double _floorLeft = 110, _floorRight = 1426;
  static const double _roofTop = 190; // tip of the pavilion's roof
  static const double _skyLeft = 1025; // open sky right of the roof
  static const double _logoAspect = 1000 / 427;

  /// Left to right on the stage; the seal sits between bầu and tranh.
  static const List<InstrumentId> stageOrder = [
    InstrumentId.trung,
    InstrumentId.sao,
    InstrumentId.bau,
    InstrumentId.tranh,
    InstrumentId.trong,
    InstrumentId.gong,
  ];

  final Size size;
  final EdgeInsets insets;

  late final double stageHeight;
  late final double plateScale;
  late final Rect plateRect;
  late final double floorY;
  late final double stageSpacing, stagePlayerHeight;
  late final double sealDiameter;
  late final Offset sealCenter;
  late final double mascotHeight;
  late final double waitSpacing, waitFeetY, waitPlayerHeight;
  late final Rect scrollRect;

  final Map<InstrumentId, double> _stageX = {};
  final Map<InstrumentId, double> _waitX = {};

  double _px(double x) => plateRect.left + x * plateScale;
  double _py(double y) => plateRect.top + y * plateScale;

  /// Feet position of a player standing on the stage.
  Offset stageFeet(InstrumentId id) => Offset(_stageX[id]!, floorY);

  /// Feet position of a player in the waiting row.
  Offset waitFeet(InstrumentId id) => Offset(_waitX[id]!, waitFeetY);

  /// A drop above this line puts the player on the stage.
  bool isOnStage(Offset p) => p.dy < stageHeight;
}
