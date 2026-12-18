/// Plays SFZ instruments with sfizz, the same engine the Melobi Max patch uses.
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

final class _Stats extends Struct {
  @Int32()
  external int sampleRate;
  @Int32()
  external int periodFrames;
  @Int32()
  external int running;
  @Int32()
  external int activeVoices;
  @Int64()
  external int framesRendered;
  @Int64()
  external int lateCallbacks;
  @Int64()
  external int droppedEvents;
  @Float()
  external double peak;
  @Float()
  external double load;
}

/// A snapshot of how the audio engine is doing.
class EngineStats {
  EngineStats._(_Stats s)
      : sampleRate = s.sampleRate,
        periodFrames = s.periodFrames,
        running = s.running != 0,
        activeVoices = s.activeVoices,
        framesRendered = s.framesRendered,
        lateCallbacks = s.lateCallbacks,
        droppedEvents = s.droppedEvents,
        peak = s.peak,
        load = s.load;

  final int sampleRate;

  /// Frames per audio callback. Lower means less delay after a touch.
  final int periodFrames;
  final bool running;
  final int activeVoices;
  final int framesRendered;

  /// Callbacks that missed their deadline, which are heard as clicks.
  final int lateCallbacks;
  final int droppedEvents;

  /// Highest output level since the previous snapshot.
  final double peak;

  /// Worst share of the deadline used since the previous snapshot; 1 is late.
  final double load;

  @override
  String toString() =>
      'EngineStats(rate $sampleRate, period $periodFrames, running $running, '
      'voices $activeVoices, frames $framesRendered, late $lateCallbacks, '
      'dropped $droppedEvents, peak ${peak.toStringAsFixed(3)}, '
      'load ${load.toStringAsFixed(3)})';
}

class SfizzException implements Exception {
  SfizzException(this.message);
  final String message;
  @override
  String toString() => 'SfizzException: $message';
}

DynamicLibrary _open() {
  // Lets tests on a computer point at a desktop build of the library.
  final override = Platform.environment['SFIZZ_ENGINE_LIBRARY'];
  if (override != null) return DynamicLibrary.open(override);
  if (Platform.isIOS) {
    return DynamicLibrary.open('sfizz_engine.framework/sfizz_engine');
  }
  if (Platform.isAndroid) return DynamicLibrary.open('libsfizz_engine.so');
  if (Platform.isMacOS) {
    // CocoaPods copies the dylib into Melobi.app/Contents/Frameworks, which is
    // on the app's rpath.
    return DynamicLibrary.open('libsfizz_engine.dylib');
  }
  throw UnsupportedError('sfizz_engine supports Android, iOS and macOS');
}

class _Native {
  _Native(DynamicLibrary l)
      : open = l.lookupFunction<Int32 Function(Int32), int Function(int)>(
            'sfe_open'),
        openOffline =
            l.lookupFunction<Int32 Function(Int32), int Function(int)>(
                'sfe_open_offline'),
        start = l.lookupFunction<Int32 Function(), int Function()>('sfe_start'),
        stop = l.lookupFunction<Int32 Function(), int Function()>('sfe_stop'),
        close = l.lookupFunction<Void Function(), void Function()>('sfe_close'),
        load = l.lookupFunction<Int32 Function(Int32, Pointer<Utf8>),
            int Function(int, Pointer<Utf8>)>('sfe_load'),
        unload = l.lookupFunction<Void Function(Int32), void Function(int)>(
            'sfe_unload'),
        preloaded = l.lookupFunction<Int32 Function(Int32), int Function(int)>(
            'sfe_preloaded_samples'),
        unknownOpcodes = l.lookupFunction<
            Int32 Function(Int32, Pointer<Utf8>, Int32),
            int Function(int, Pointer<Utf8>, int)>('sfe_unknown_opcodes'),
        noteOn = l.lookupFunction<Void Function(Int32, Int32, Int32),
            void Function(int, int, int)>('sfe_note_on', isLeaf: true),
        noteOff = l.lookupFunction<Void Function(Int32, Int32),
            void Function(int, int)>('sfe_note_off', isLeaf: true),
        allOff = l.lookupFunction<Void Function(Int32), void Function(int)>(
            'sfe_all_off',
            isLeaf: true),
        bend = l.lookupFunction<Void Function(Int32, Float),
            void Function(int, double)>('sfe_bend', isLeaf: true),
        cc = l.lookupFunction<Void Function(Int32, Int32, Float),
            void Function(int, int, double)>('sfe_cc', isLeaf: true),
        gain = l.lookupFunction<Void Function(Int32, Float),
            void Function(int, double)>('sfe_gain', isLeaf: true),
        master = l.lookupFunction<Void Function(Float), void Function(double)>(
            'sfe_master',
            isLeaf: true),
        stats = l.lookupFunction<Void Function(Pointer<_Stats>),
            void Function(Pointer<_Stats>)>('sfe_get_stats'),
        render = l.lookupFunction<Int32 Function(Pointer<Float>, Int32),
            int Function(Pointer<Float>, int)>('sfe_render');

  final int Function(int) open;
  final int Function(int) openOffline;
  final int Function() start;
  final int Function() stop;
  final void Function() close;
  final int Function(int, Pointer<Utf8>) load;
  final void Function(int) unload;
  final int Function(int) preloaded;
  final int Function(int, Pointer<Utf8>, int) unknownOpcodes;
  final void Function(int, int, int) noteOn;
  final void Function(int, int) noteOff;
  final void Function(int) allOff;
  final void Function(int, double) bend;
  final void Function(int, int, double) cc;
  final void Function(int, double) gain;
  final void Function(double) master;
  final void Function(Pointer<_Stats>) stats;
  final int Function(Pointer<Float>, int) render;
}

/// The one audio engine in the process. Holds up to [slots] instruments.
class SfizzEngine {
  SfizzEngine._(this._n);

  static const slots = 8;
  static _Native? _library;
  static _Native get _native => _library ??= _Native(_open());

  final _Native _n;

  /// Opens the device's audio output. Call [start] to begin playing.
  static SfizzEngine open({int sampleRate = 0}) {
    final code = _native.open(sampleRate);
    if (code != 0) throw SfizzException('audio output failed to open ($code)');
    return SfizzEngine._(_native);
  }

  /// Opens without sound; pull audio with [render]. For tests.
  static SfizzEngine openOffline({int sampleRate = 48000}) {
    final code = _native.openOffline(sampleRate);
    if (code != 0) throw SfizzException('engine failed to open ($code)');
    return SfizzEngine._(_native);
  }

  void start() {
    final code = _n.start();
    if (code != 0) throw SfizzException('audio output failed to start ($code)');
  }

  void stop() => _n.stop();
  void close() => _n.close();

  /// Loads an `.sfz` file from disk and returns its number of regions.
  ///
  /// Samples are read on another isolate, so the UI stays smooth.
  Future<int> load(int slot, String sfzPath) async {
    final regions = await Isolate.run(() {
      final path = sfzPath.toNativeUtf8();
      try {
        return _native.load(slot, path);
      } finally {
        malloc.free(path);
      }
    });
    if (regions < 0) {
      throw SfizzException('could not load $sfzPath ($regions)');
    }
    return regions;
  }

  void unload(int slot) => _n.unload(slot);

  /// How many sample files sfizz found and loaded for [slot].
  int preloadedSamples(int slot) => _n.preloaded(slot);

  /// Opcodes in the `.sfz` that sfizz does not support.
  String unknownOpcodes(int slot) {
    const size = 4096;
    final buffer = malloc<Uint8>(size).cast<Utf8>();
    try {
      return _n.unknownOpcodes(slot, buffer, size) <= 0
          ? ''
          : buffer.toDartString();
    } finally {
      malloc.free(buffer);
    }
  }

  void noteOn(int slot, int note, int velocity) =>
      _n.noteOn(slot, note, velocity);
  void noteOff(int slot, int note) => _n.noteOff(slot, note);
  void allOff(int slot) => _n.allOff(slot);

  /// [amount] is -1..1 across the bend range set in the `.sfz` file.
  void bend(int slot, double amount) => _n.bend(slot, amount);
  void cc(int slot, int number, double value) => _n.cc(slot, number, value);

  /// Linear gain for one instrument, smoothed to avoid clicks.
  void setGain(int slot, double gain) => _n.gain(slot, gain);
  void setMaster(double gain) => _n.master(gain);

  EngineStats get stats {
    final p = calloc<_Stats>();
    try {
      _n.stats(p);
      return EngineStats._(p.ref);
    } finally {
      calloc.free(p);
    }
  }

  /// Renders interleaved stereo. Only after [openOffline].
  Float32List render(int frames) {
    final p = malloc<Float>(frames * 2);
    try {
      if (_n.render(p, frames) != frames) {
        throw SfizzException('render works only on an offline engine');
      }
      return Float32List.fromList(p.asTypedList(frames * 2));
    } finally {
      malloc.free(p);
    }
  }
}
