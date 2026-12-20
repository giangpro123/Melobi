import 'package:flutter/widgets.dart';

import 'settings_store.dart';

/// Gives the widget tree the [SettingsStore] and rebuilds dependents on change.
class SettingsScope extends InheritedNotifier<SettingsStore> {
  const SettingsScope({
    super.key,
    required SettingsStore store,
    required super.child,
  }) : super(notifier: store);

  static SettingsStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}
