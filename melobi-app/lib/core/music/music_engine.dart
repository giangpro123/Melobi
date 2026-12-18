import 'dart:async';

import '../backend.dart';
import '../voice_sink.dart';
import 'clock.dart';
import 'instrument_engine.dart';
import 'loops.dart';
import 'scale.dart';
import 'scheduler.dart';

/// The whole of Melobi.maxpat except the audio: clock, key and scale, the six
/// instruments, the metronome and the mixer controls. Pure Dart; all time goes
/// through the injected [Scheduler] and all sound through the [VoiceSink].
class MusicEngine {
  MusicEngine({
    required VoiceSink sink,
    required Scheduler scheduler,
    Map<InstrumentId, LoopTable> loops = const {},
  })  : _sink = sink,
        _scheduler = scheduler {
    _clock = MusicClock(scheduler, onStep: _onStep);
    for (final id in InstrumentId.values) {
      _engines[id] = InstrumentEngine(
        id: id,
        sink: sink,
        scheduler: scheduler,
        settings: _settings,
        stepMs: () => _clock.stepMs,
        emit: _events.add,
        click: _click,
        loops: loops[id],
      );
    }
  }

  final VoiceSink _sink;
  final Scheduler _scheduler;
  final ScaleSettings _settings = ScaleSettings();
  final StreamController<BackendEvent> _events =
      StreamController<BackendEvent>.broadcast(sync: true);
  final Map<InstrumentId, InstrumentEngine> _engines = {};
  late final MusicClock _clock;
  bool _metronome = false;

  Stream<BackendEvent> get events => _events.stream;
  MusicClock get clock => _clock;
  ScaleSettings get settings => _settings;
  Scheduler get scheduler => _scheduler;
  InstrumentEngine engine(InstrumentId id) => _engines[id]!;

  void _click(bool accent) => _sink.click(accent: accent);

  /// `r nc.step`, in the order: app beacon, per-instrument logic, metronome.
  void _onStep(int step) {
    _events.add(StepEvent(step));
    for (final id in InstrumentId.values) {
      _engines[id]!.onStep(step);
    }
    // p metronome: a click on every quarter note, accent on the bar line.
    if (_metronome && step % 4 == 0) _click(step % 16 == 0);
  }

  /// The loadmess values in Melobi.maxpat: volumes 100, reverb 20, master 100.
  void applyInitialLevels() {
    for (final id in InstrumentId.values) {
      _sink.setVolume(id, 100);
    }
    _sink.setReverb(20);
    _sink.setMaster(100);
  }

  void setLoops(InstrumentId id, LoopTable table) =>
      _engines[id]!.looper.table = table;

  // ---- touch ----

  void touch(InstrumentId id, TouchPoint point) =>
      _engines[id]!.handler.touch(point);

  void rod(TouchPoint point) =>
      _engines[InstrumentId.bau]!.handler.rod(point);

  // ---- nc.controls ----

  /// `<id>_on` / `<id>.band`. Switching an instrument on also starts play.
  void setBandOn(InstrumentId id, bool on) {
    _engines[id]!.setOn(on);
    if (on) setPlaying(true);
  }

  void setSource(InstrumentId id, LoopSource source) =>
      _engines[id]!.looper.setSource(source.index);

  /// The Rec button. Pressing it also selects Mine, switches the instrument on
  /// and starts play (the `t b b b` in `nc.controls`).
  void setRecord(InstrumentId id, bool on) {
    final engine = _engines[id]!;
    if (on) {
      setSource(id, LoopSource.mine);
      engine.setOn(true);
    }
    engine.recArm.setRec(on);
    // Play starts last, so a count-in armed now begins on the first step.
    if (on) setPlaying(true);
  }

  void clearLoop(InstrumentId id) => _engines[id]!.looper.clear();

  void setVolume(InstrumentId id, int value) => _sink.setVolume(id, value);

  /// Changing it changes the pitch every step maps to, so held notes are
  /// released first (like a key or scale change).
  void setFreeScale(InstrumentId id, bool free) {
    final engine = _engines[id]!;
    if (engine.freeScale == free) return;
    engine.flush();
    engine.freeScale = free;
  }

  // ---- p clock, p key_and_scale, p mixer, p metronome ----

  void setPlaying(bool playing) {
    if (playing == _clock.running) return;
    if (playing) {
      _clock.start();
    } else {
      _clock.stop();
      _flushAll();
      // With the clock stopped a count-in or recording cannot go on: notes
      // would all quantise onto one step of the Mine loop.
      for (final e in _engines.values) {
        if (e.recArm.state != 0) e.recArm.setRec(false);
      }
    }
  }

  void setTempo(int bpm) => _clock.setBpm(bpm);

  void setKey(int index) {
    _flushAll();
    _settings.setKey(index);
  }

  void setScale(ScaleId scale) {
    _flushAll();
    _settings.scale = scale;
  }

  void setReverb(int value) => _sink.setReverb(value);
  void setMaster(int value) => _sink.setMaster(value);
  void setMetronome(bool on) => _metronome = on;

  void _flushAll() {
    for (final e in _engines.values) {
      e.flush();
    }
  }

  Future<void> dispose() async {
    _clock.stop();
    for (final e in _engines.values) {
      e.dispose();
    }
    await _events.close();
  }
}
