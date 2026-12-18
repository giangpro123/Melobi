import 'package:flutter/material.dart';

import '../../core/backend.dart';

/// Design tokens from art/ART-DIRECTION.md.
class MelobiTokens extends ThemeExtension<MelobiTokens> {
  const MelobiTokens({
    this.ink = const Color(0xFF4E2E3D),
    this.white = const Color(0xFFFFFFFF),
    this.turmeric = const Color(0xFFFFC21A),
    this.paper = const Color(0xFFFFF6EE),
    this.sonRed = const Color(0xFFF2735C),
    this.printInk = const Color(0xFF4E2E3D),
    this.leaf = const Color(0xFF4F8A6E),
    this.hoe = const Color(0xFFFFC95C),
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

  /// The Melobi brand palette (from the logo): [paper] cream, [sonRed] the
  /// mascot's coral (a shade deeper so white text on it stays readable),
  /// [printInk] the logo's plum for outlines and text, [leaf] sage green and
  /// [hoe] butter yellow for highlights. The names are kept from the earlier
  /// woodblock look so the widgets did not need renaming.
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
    // Soft pastels taken from each player's costume, all light enough for
    // the plum text.
    InstrumentId.bau: Color(0xFF9DB4EC), // the blue áo dài
    InstrumentId.tranh: Color(0xFFF8BFCB), // the pink áo dài
    InstrumentId.sao: Color(0xFFE2C29B), // the brown áo bà ba
    InstrumentId.trung: Color(0xFFF2A08C), // the red woven bands
    InstrumentId.trong: Color(0xFFA9D6BC), // the green sash
    InstrumentId.gong: Color(0xFFF3CD7A), // bronze
  };

  static const Set<InstrumentId> _darkFields = {};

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
