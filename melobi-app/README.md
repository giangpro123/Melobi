# Melobi app

The Flutter app for Android and iOS (plus macOS for development). It plays the six instruments on the device with sfizz; the Max 9 patch in `../Melobi/` is an optional sound host over OSC.

Tested with **Flutter 3.44.8 (stable)**, Dart 3.12, JDK 17, Android SDK 36, Xcode 27.

## 1. Install the tools

### Flutter

Official guide: <https://docs.flutter.dev/install/manual>. Short version:

**macOS** (Apple Silicon; Flutter is dropping Intel Macs)

```bash
xcode-select --install                      # git and the command-line tools
git clone https://github.com/flutter/flutter.git -b stable ~/flutter
echo 'export PATH="$HOME/flutter/bin:$PATH"' >> ~/.zshrc && source ~/.zshrc
flutter --version                           # downloads the Dart SDK on first run
```

**Windows**

1. Install [Git for Windows](https://git-scm.com/downloads/win).
2. Download the Flutter SDK zip from <https://docs.flutter.dev/install/manual> and extract it to a folder with no spaces, e.g. `C:\dev\flutter`.
3. Add `C:\dev\flutter\bin` to your user `Path` (Start, "Edit environment variables for your account"), then open a new terminal and run `flutter --version`.

**Linux**

```bash
sudo apt-get install -y curl git unzip xz-utils zip libglu1-mesa
git clone https://github.com/flutter/flutter.git -b stable ~/flutter
echo 'export PATH="$HOME/flutter/bin:$PATH"' >> ~/.bashrc && source ~/.bashrc
```

### Android (for the APK)

- **JDK 17.** Newer JDKs can break the Gradle build. macOS: `brew install openjdk@17`. Then `flutter config --jdk-dir <path to JDK 17>` if `flutter doctor` picks another one.
- **Android SDK.** Easiest: install [Android Studio](https://developer.android.com/studio), open SDK Manager, add the Android SDK platform and "Command-line Tools (latest)". Without Android Studio, put the command-line tools in `<sdk>/cmdline-tools/latest`, then:

  ```bash
  sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"
  flutter config --android-sdk <sdk path>
  ```

- Accept the licences: `flutter doctor --android-licenses`

### iOS (Mac only)

Install Xcode from the App Store, then:

```bash
sudo xcodebuild -runFirstLaunch
brew install cocoapods
```

### Other

- **ffmpeg** (converts the instrument samples): macOS `brew install ffmpeg`, Windows `winget install ffmpeg`, Linux `sudo apt-get install ffmpeg`.
- **Python 3.**

Check everything with:

```bash
flutter doctor
```

## 2. Get the code and the instruments

```bash
git clone https://github.com/giangpro123/Melobi.git
cd Melobi/melobi-app
git checkout flutter-app                  # until the PR is merged
python3 tool/prepare_instruments.py       # WAV samples in ../Melobi -> FLAC in assets/instruments/
flutter pub get
```

`assets/instruments/` is not in git. The app will not build without that step, and it must be run again if the samples in `../Melobi/samples/` change.

The native sound library (`packages/sfizz_engine`) is prebuilt for every platform and committed, so no NDK or CMake is needed. Only after changing its C++ code: `packages/sfizz_engine/tool/build_native.sh` (needs CMake, the Android NDK and Xcode).

## 3. Build and run

| What | Command | Output |
|---|---|---|
| Android APK | `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` (about 80 MB) |
| Smaller APKs, one per phone type | `flutter build apk --release --split-per-abi` | `app-arm64-v8a-release.apk` fits almost every phone |
| Play Store bundle | `flutter build appbundle` | `build/app/outputs/bundle/release/app-release.aab` |
| iPhone / iPad | `flutter build ios --release`, or open `ios/Runner.xcworkspace` in Xcode, set your team under Signing, and Run | |
| Run on a plugged-in phone | `flutter devices`, then `flutter run -d <id>` | |
| Run on the Mac (development) | `flutter run -d macos` | |
| Website | `flutter build web --release --no-web-resources-cdn --base-href /Melobi/` | `build/web` |
| Run in the browser (development) | `flutter run -d chrome` | |

Install the APK on a phone with `adb install -r build/app/outputs/flutter-apk/app-release.apk`, or copy the file to the phone and open it (allow "install unknown apps").

The release APK is signed with Flutter's debug key: fine for installing on your own devices, but the Play Store needs your own key (see <https://docs.flutter.dev/deployment/android>).

### The website

`.github/workflows/web.yml` tests, builds and publishes the site to the `gh-pages`
branch each time the app changes on `main`. `--base-href` must be the repository
name, because GitHub Pages serves the site from that folder.

The sfizz engine is native code, so the browser uses `lib/core/audio/web/` instead:
the same `.sfz` files and samples, played with Web Audio. `test/web` renders notes in
Chrome and checks their level, decay and brightness against sfizz. After changing an
instrument, refresh those numbers with `test/audio/web_reference_test.dart` (the
command is at the top of the file). An SFZ opcode the web player does not know fails
the test. The Max link needs UDP, so it is not available in the browser.

## 4. Check it

```bash
flutter analyze
flutter test
```

The sound-engine tests are skipped unless they can find the native library. On a Mac:

```bash
SFIZZ_ENGINE_LIBRARY=$PWD/packages/sfizz_engine/macos/libsfizz_engine.dylib flutter test
```

More on the Mac target, muting sound while developing, and the art tools: [`tool/README.md`](tool/README.md).

The browser's sound (needs Chrome): `flutter test --platform chrome test/web`
