import 'package:flutter/services.dart' show rootBundle;

import 'backend.dart';
import 'music/looper.dart';
import 'music/loops.dart';
import 'music/music_engine.dart';
import 'music/scheduler.dart';
import 'voice_sink.dart';

/// Loads `assets/loops/<id>.loops.txt` (copies of `Melobi/<id>.loops.txt`).
Future<String> loadLoopAsset(InstrumentId id) =>
    rootBundle.loadString('assets/loops/${id.name}.loops.txt');

/// [MelobiBackend] that plays on the device: the Dart port of the Max patch
/// driving any [VoiceSink].
class LocalBackend implements MelobiBackend {
  /// [scheduler] is the time source (defaults to real time; tests inject a
  /// fake). [loopLoader] reads the pattern text for an instrument.
  LocalBackend({
    required VoiceSink sink,
    Scheduler? scheduler,
    Future<String> Function(InstrumentId id)? loopLoader,
  })  : _sink = sink,
        _loopLoader = loopLoader ?? loadLoopAsset,
        _engine = MusicEngine(
          sink: sink,
          scheduler: scheduler ?? SystemScheduler(),
        );

  final VoiceSink _sink;
  final Future<String> Function(InstrumentId id) _loopLoader;
  final MusicEngine _engine;

  /// The music core, exposed for tests and tools.
  MusicEngine get engine => _engine;

  @override
  Stream<BackendEvent> get events => _engine.events;

  @override
  Future<void> start() async {
    // The patterns first: the stage shows them (and Max mode needs them)
    // even if the device's sound fails to start.
    for (final id in InstrumentId.values) {
      _engine.setLoops(id, LoopTable.parse(await _loopLoader(id)));
    }
    await _sink.load();
    _engine.applyInitialLevels();
  }

  /// The app went to the background: stop the band's clock, release every
  /// note and stop the audio device.
  void suspendAudio() {
    _engine.setPlaying(false);
    _sink.suspend();
  }

  /// The app is in front again.
  void resumeAudio() => _sink.resume();

  @override
  Future<void> dispose() async {
    await _engine.dispose();
    await _sink.dispose();
  }

  @override
  void touch(InstrumentId id, TouchPoint point) => _engine.touch(id, point);

  @override
  void rod(TouchPoint point) => _engine.rod(point);

  @override
  void setBandOn(InstrumentId id, bool on) => _engine.setBandOn(id, on);

  /// True once [id] has a recorded "Mine" loop (any note in its 32 steps).
  bool hasRecording(InstrumentId id) {
    final table = _engine.engine(id).looper.table;
    for (var i = 0; i < Looper.loopSteps; i++) {
      if (table.lookup(Looper.mineBase + i).isNotEmpty) return true;
    }
    return false;
  }

  @override
  void setSource(InstrumentId id, LoopSource source) =>
      _engine.setSource(id, source);

  @override
  void setRecord(InstrumentId id, bool on) => _engine.setRecord(id, on);

  @override
  void clearLoop(InstrumentId id) => _engine.clearLoop(id);

  @override
  void setVolume(InstrumentId id, int value) => _engine.setVolume(id, value);

  @override
  void setPlaying(bool playing) => _engine.setPlaying(playing);

  /// [bpm] is real beats per minute (clamped to the patch's 60..140), not the
  /// 0..80 slider value.
  @override
  void setTempo(int bpm) => _engine.setTempo(bpm);

  @override
  void setKey(int index) => _engine.setKey(index);

  @override
  void setScale(ScaleId scale) => _engine.setScale(scale);

  @override
  void setReverb(int value) => _engine.setReverb(value);

  @override
  void setMaster(int value) => _engine.setMaster(value);

  @override
  void setMetronome(bool on) => _engine.setMetronome(on);

  /// Per-instrument "free scale": the steps are read as semitones instead of
  /// being locked to the chosen scale. Not part of [MelobiBackend].
  void setFreeScale(InstrumentId id, bool free) =>
      _engine.setFreeScale(id, free);
}
