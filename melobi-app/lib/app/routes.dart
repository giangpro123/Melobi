import 'package:flutter/material.dart';

import '../core/backend.dart';
import 'adult/adult_screen.dart';
import 'screens/instrument_card_screen.dart';
import 'screens/instrument_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/stage_screen.dart';

/// Plain Navigator with named routes: four screens do not need go_router, and
/// it keeps the dependency list short. Instrument routes carry the id in the
/// path, e.g. `/instrument/bau`, `/card/gong`.
class Routes {
  static const stage = '/';
  static const settings = '/settings';
  static const adult = '/adult';
  static String instrument(InstrumentId id) => '/instrument/${id.name}';
  static String card(InstrumentId id) => '/card/${id.name}';

  /// The guided lesson on an instrument; pops with the stars (1..3), or
  /// null if the child went back early.
  static String lesson(InstrumentId id) => '/lesson/${id.name}';

  static Route<Object?> generate(RouteSettings s) {
    final uri = Uri.parse(s.name ?? '/');
    final seg = uri.pathSegments;
    Widget page = const StageScreen();
    if (seg.isNotEmpty) {
      switch (seg.first) {
        case 'settings':
          page = const SettingsScreen();
        case 'adult':
          page = const AdultScreen();
        case 'instrument' || 'card' || 'lesson':
          final id = seg.length > 1
              ? InstrumentId.values.where((e) => e.name == seg[1]).firstOrNull
              : null;
          if (id != null) {
            page = switch (seg.first) {
              'card' => InstrumentCardScreen(id: id),
              'lesson' => InstrumentScreen(id: id, lesson: true),
              _ => InstrumentScreen(id: id),
            };
          }
      }
    }
    return MaterialPageRoute<Object?>(settings: s, builder: (_) => page);
  }
}
