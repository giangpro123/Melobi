# sfizz_engine

Plays the Melobi instruments on Android and iOS with [sfizz](https://github.com/sfztools/sfizz), the same engine the Max patch uses.

sfizz itself is not modified. This plugin adds a small C layer (`src/sfizz_engine.cpp`) that mixes the instruments, opens the audio output with miniaudio, and passes notes from Dart to the audio thread safely.

```dart
final engine = SfizzEngine.open();
await engine.load(0, '/path/to/tranh.sfz'); // a real file, not a Flutter asset
engine.start();
engine.noteOn(0, 60, 100);
engine.noteOff(0, 60);
```

The native libraries are already built and included, so building an app needs nothing extra. Supported: Android 7 (API 24) or later, iOS 15 or later.

## Matching Max
Max uses sfizz 1.2.3. This plugin uses a newer commit because it supports phones, and switches on sfizz's "legacy levels" so the loudness matches 1.2.3. Voices (64) and volume (0 dB) come from the Max presets. Max's reverb is not part of sfizz and is not included here.

## Tests
None of these make a sound unless you ask for live notes.

```bash
tool/build_native.sh host
SFIZZ_ENGINE_LIBRARY=build/native/host/libsfizz_engine.dylib flutter test

cd example
tool/prepare_instruments.py                     # makes the FLAC samples; needs ffmpeg
flutter test integration_test/device_test.dart -d <device>
```

Add `--dart-define=LIVE_NOTES=true` to play notes through the device's speaker.

## Rebuilding the native libraries
Needed only after changing `src/` or the sfizz version. Needs CMake, Xcode and the Android NDK.

```bash
ANDROID_NDK_HOME=/path/to/ndk tool/build_native.sh
```

Third-party licences are in `LICENSE`.
