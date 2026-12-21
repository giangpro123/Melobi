import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// DEVELOPMENT MUTE.
///
/// Sound is on everywhere by default. To run a macOS build silently (no audio
/// device is opened at all):
///   flutter run -d macos --dart-define=MELOBI_SOUND=false
///
/// Android and iOS always play sound.
const bool melobiSoundRequested = bool.fromEnvironment(
  'MELOBI_SOUND',
  defaultValue: true,
);

/// True when the engine must open without an audio device.
bool get melobiSoundMuted => Platform.isMacOS && !melobiSoundRequested;

/// Logs, once at start-up, whether sound is live or muted.
void logSoundMode() {
  debugPrint(
    melobiSoundMuted
        ? '[melobi] SOUND MUTED (MELOBI_SOUND=false).'
        : '[melobi] SOUND LIVE.',
  );
}
