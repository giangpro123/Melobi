import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../l10n/app_localizations.dart';
import 'backend/backend_controller.dart';
import 'backend/loading_splash.dart';
import 'routes.dart';
import 'settings/settings_scope.dart';
import 'settings/settings_store.dart';
import 'theme/melobi_theme.dart';

class MelobiApp extends StatelessWidget {
  const MelobiApp({super.key, required this.settings, this.backend});
  final SettingsStore settings;

  /// The sound. Null only in tests that do not need one.
  final BackendController? backend;

  @override
  Widget build(BuildContext context) {
    final backend = this.backend;
    final app = SettingsScope(
      store: settings,
      child: Builder(
        builder: (context) {
          final s = SettingsScope.of(context);
          return MaterialApp(
            onGenerateTitle: (c) => AppLocalizations.of(c).appName,
            theme: buildMelobiTheme(),
            locale: Locale(s.language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            initialRoute: Routes.stage,
            onGenerateRoute: Routes.generate,
            builder: backend == null
                ? null
                : (context, child) => _Splash(child: child!),
          );
        },
      ),
    );
    return backend == null
        ? app
        : BackendScope(controller: backend, child: app);
  }
}

/// Shows [LoadingSplash] until the instruments are ready.
class _Splash extends StatelessWidget {
  const _Splash({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final b = BackendScope.of(context);
    final l = AppLocalizations.of(context);
    final Widget? banner = b.error == null
        ? null
        : MaterialBanner(
            content: Text(l.soundError),
            actions: const [SizedBox.shrink()],
          );
    if (b.ready) {
      return banner == null
          ? child
          : Column(children: [Material(child: banner), Expanded(child: child)]);
    }
    return LoadingSplash(progress: b.progress);
  }
}
