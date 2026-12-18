#!/bin/bash
# Rebuilds the native libraries that ship inside this plugin.
# App developers don't need this: the built files are already in the plugin.
#
#   tool/build_native.sh [host] [android] [ios]     (default: all)
#
# Needs: CMake, the Android NDK (ANDROID_NDK_HOME) and Xcode.
# SFIZZ_SOURCE_DIR may point at an existing checkout; otherwise it is cloned.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SFIZZ_COMMIT=66a100cae8b7233f94009e70c313300743077d1f
WORK="${WORK_DIR:-$ROOT/build/native}"
SRC="${SFIZZ_SOURCE_DIR:-$WORK/sfizz}"
export CPM_SOURCE_CACHE="${CPM_SOURCE_CACHE:-$WORK/cpm}"
TARGETS="${*:-host android ios}"
JOBS="$(getconf _NPROCESSORS_ONLN)"
mkdir -p "$WORK"

if [ ! -d "$SRC" ]; then
  git clone https://github.com/sfztools/sfizz.git "$SRC"
  git -C "$SRC" checkout -q "$SFIZZ_COMMIT"
fi

build() { # name, cmake args...
  local name="$1"; shift
  echo "== $name"
  { cmake -S "$ROOT/src" -B "$WORK/$name" -DSFIZZ_SOURCE_DIR="$SRC" \
      -DCMAKE_BUILD_TYPE=Release "$@" &&
    cmake --build "$WORK/$name" --target sfizz_engine -j "$JOBS"
  } > "$WORK/$name.log" 2>&1 || {
    grep -nE 'error|Error' "$WORK/$name.log" | head -20
    echo "FAILED: $name, see $WORK/$name.log"
    exit 1
  }
}

for target in $TARGETS; do
  case "$target" in
  host)
    # macOS: arm64, runs on macOS 12 or newer. Copied into the plugin's macos/
    # folder, which Flutter bundles into the app.
    build host -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0 -DCMAKE_OSX_ARCHITECTURES=arm64
    cp "$WORK/host/libsfizz_engine.dylib" "$ROOT/macos/libsfizz_engine.dylib"
    ;;
  android)
    : "${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to the NDK folder}"
    STRIP="$(ls "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin/llvm-strip | head -1)"
    for abi in arm64-v8a armeabi-v7a x86_64; do
      build "android-$abi" -DANDROID_ABI=$abi -DANDROID_PLATFORM=24 \
        -DANDROID_STL=c++_static \
        -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake"
      out="$ROOT/android/src/main/jniLibs/$abi"
      mkdir -p "$out"
      "$STRIP" -o "$out/libsfizz_engine.so" "$WORK/android-$abi/libsfizz_engine.so"
    done
    ;;
  ios)
    ios=(-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0
         -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY)
    build ios-device "${ios[@]}" -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64
    build ios-sim "${ios[@]}" -DCMAKE_OSX_SYSROOT=iphonesimulator -DCMAKE_OSX_ARCHITECTURES=arm64
    out="$ROOT/ios/sfizz_engine/Frameworks/sfizz_engine.xcframework"
    rm -rf "$out"
    mkdir -p "$(dirname "$out")"
    xcodebuild -create-xcframework \
      -framework "$WORK/ios-device/sfizz_engine.framework" \
      -framework "$WORK/ios-sim/sfizz_engine.framework" -output "$out"
    ;;
  *)
    echo "Unknown target: $target"
    exit 2
    ;;
  esac
done
echo "Done."
