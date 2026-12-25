import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/character/mascot_figure.dart';
import '../theme/tokens.dart';

/// Loading screen shown until the instruments are ready.
///
/// It continues the native launch screen: the same warm red (the gong field,
/// also the app icon background) with the mascot at the exact centre at the
/// same size. Only the wordmark and the progress bar appear below it.
class LoadingSplash extends StatelessWidget {
  const LoadingSplash({super.key, required this.progress});

  /// 0..1, or null when unknown.
  final double? progress;

  /// Same as the native splash (`tool/make_branding.sh`).
  /// The mascot's coral, as in the app icon and the native splash.
  static const Color background = Color(0xFFFF8772);
  static const double mascotHeight = 160;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = AppLocalizations.of(context);
    final percent = ((progress ?? 0) * 100).round();
    return Material(
      key: const Key('splash'),
      color: background,
      child: LayoutBuilder(builder: (context, box) {
        final belowMascot = box.maxHeight / 2 + mascotHeight / 2 + t.spaceMd;
        return Stack(children: [
          Center(
            child: MascotFigure(height: mascotHeight, color: const Color(0xFFFFFFFF)),
          ),
          Positioned(
            top: belowMascot,
            left: 0,
            right: 0,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                l.appName,
                style: TextStyle(
                  color: t.white,
                  fontSize: t.textDisplay,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
              SizedBox(height: t.spaceMd),
              SizedBox(
                width: 240,
                child: Semantics(
                  label: l.loadingProgress(percent),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 12,
                    borderRadius: BorderRadius.circular(6),
                    color: t.turmeric,
                    backgroundColor: t.white.withValues(alpha: 0.25),
                  ),
                ),
              ),
              SizedBox(height: t.spaceMd),
              Text(
                l.loading,
                style: TextStyle(
                  color: t.white.withValues(alpha: 0.9),
                  fontSize: t.textBody,
                ),
              ),
            ]),
          ),
        ]);
      }),
    );
  }
}
