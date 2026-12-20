import 'package:flutter/material.dart';

import '../../core/backend.dart';

/// Design tokens from art/ART-DIRECTION.md.
class MelobiTokens extends ThemeExtension<MelobiTokens> {
  const MelobiTokens({
    this.ink = const Color(0xFF14213D),
    this.white = const Color(0xFFFFFFFF),
    this.turmeric = const Color(0xFFFFC21A),
    this.paper = const Color(0xFFE8C48C),
    this.sonRed = const Color(0xFFB0321E),
    this.printInk = const Color(0xFF2E2216),
    this.leaf = const Color(0xFF3D7A35),
    this.hoe = const Color(0xFFE5B62C),
    this.spaceXs = 4,
    this.spaceSm = 8,
    this.spaceMd = 16,
    this.spaceLg = 24,
    this.spaceXl = 32,
    this.radiusSm = 8,
    this.radiusMd = 16,
    this.radiusLg = 28,
    this.minTouch = 48,
    this.childTouch = 64,
    this.textBody = 18,
    this.textTitle = 28,
    this.textDisplay = 40,
  });

  final Color ink;
  final Color white;
  final Color turmeric;

  /// Đông Hồ print palette (the stage world): điệp paper, son red, carved
  /// line ink, leaf green and hòe yellow.
  final Color paper, sonRed, printInk, leaf, hoe;

  /// Display face (rounded, covers Vietnamese). Variable: set its weight with
  /// [displayWeight], not [FontWeight].
  static const String displayFont = 'Baloo2';
  static List<FontVariation> displayWeight(double w) => [FontVariation('wght', w)];
  final double spaceXs, spaceSm, spaceMd, spaceLg, spaceXl;
  final double radiusSm, radiusMd, radiusLg;

  /// Smallest allowed touch target (dp); children's controls use [childTouch].
  final double minTouch;
  final double childTouch;
  final double textBody, textTitle, textDisplay;

  /// The colour field each instrument owns.
  static const Map<InstrumentId, Color> fields = {
    InstrumentId.bau: Color(0xFFF58FAE),
    InstrumentId.tranh: Color(0xFF1F3A93),
    InstrumentId.sao: Color(0xFFA8D65C),
    InstrumentId.trung: Color(0xFF0B6E75),
    InstrumentId.trong: Color(0xFF8FD3F4),
    InstrumentId.gong: Color(0xFFC8321F),
  };

  static const Set<InstrumentId> _darkFields = {
    InstrumentId.tranh,
    InstrumentId.trung,
    InstrumentId.gong,
  };

  Color fieldOf(InstrumentId id) => fields[id]!;

  /// Text colour that is readable on the instrument's field.
  Color onFieldOf(InstrumentId id) => _darkFields.contains(id) ? white : ink;

  @override
  MelobiTokens copyWith() => this;

  @override
  MelobiTokens lerp(ThemeExtension<MelobiTokens>? other, double t) => this;
}

extension MelobiTokensContext on BuildContext {
  MelobiTokens get tokens => Theme.of(this).extension<MelobiTokens>()!;
}

/// Vietnamese names; they stay Vietnamese in every interface language.
const Map<InstrumentId, String> instrumentNames = {
  InstrumentId.bau: 'Đàn bầu',
  InstrumentId.tranh: 'Đàn tranh',
  InstrumentId.sao: 'Sáo trúc',
  InstrumentId.trung: "Đàn t'rưng",
  InstrumentId.trong: 'Trống cơm',
  InstrumentId.gong: 'Cồng chiêng',
};
