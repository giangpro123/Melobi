import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../adaptive_scaffold.dart';
import '../adult/adult_gate.dart';
import '../settings/settings_scope.dart';
import '../theme/tokens.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = SettingsScope.of(context);
    final t = context.tokens;
    return AdaptiveScaffold(
      title: l.settings,
      body: ListView(
        padding: EdgeInsets.all(t.spaceMd),
        children: [
          Text(l.language, style: Theme.of(context).textTheme.titleLarge),
          SizedBox(height: t.spaceSm),
          SegmentedButton<String>(
            key: const Key('language-switch'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: 'vi',
                label: Text(l.languageVi, key: const Key('lang-vi')),
              ),
              ButtonSegment(
                value: 'en',
                label: Text(l.languageEn, key: const Key('lang-en')),
              ),
            ],
            selected: {s.language},
            onSelectionChanged: (v) => s.setLanguage(v.first),
          ),
          SizedBox(height: t.spaceLg),
          // Story: start helping the musicians again from the first one.
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('story-restart'),
              icon: const Icon(Icons.replay_rounded),
              label: Text(l.storyRestart),
              onPressed: s.storyDoneSet.isEmpty && !s.storyFinished
                  ? null
                  : () async {
                      await s.resetStory();
                      if (context.mounted) {
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          SnackBar(content: Text(l.storyRestartHint)),
                        );
                      }
                    },
            ),
          ),
          SizedBox(height: t.spaceXl),
          const Center(child: AdultGate()),
        ],
      ),
    );
  }
}
