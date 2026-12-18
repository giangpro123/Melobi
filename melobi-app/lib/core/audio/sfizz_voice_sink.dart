import 'dart:async';
import 'dart:io';
import 'dart:math' show sqrt;

import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:sfizz_engine/sfizz_engine.dart';

import '../backend.dart';
import '../voice_sink.dart';
import 'click_sound.dart';
import 'mascot_voice.dart';
import 'dev_mute.dart';
import 'instrument_assets.dart';

export 'instrument_assets.dart' show LoadProgress, LoadStage;

/// Plays the instruments on the device with sfizz, with no Max involved.
///
/// One engine slot per instrument (index of [InstrumentId]); slot 6 is the
/// metronome click. Level mapping follows the Max patch:
///  * instrument volume `v` (slider 0..127, 100 = unity) -> gain `(v/100)^2`,
///    as in `nc.sound`; the presets keep sfizz itself at 0 dB.
///  * master `v` (0..127, Max starts at 100) -> gain `(v/110)^2`, as in `p mixer`.
///    The engine has its own limiter, standing in for Max's -0.3 dB ceiling.
///
/// Reverb: Max uses an Ableton reverb (`abl.device.reverb2~`) that sfizz does
/// not have, so [setReverb] only remembers the value ([reverb]) and changes
/// nothing you can hear.
class SfizzVoiceSink implements VoiceSink, MascotVoice {
  SfizzVoiceSink({
    SfizzEngine Function()? openEngine,
    Future<Directory> Function()? storage,
    InstrumentAssets Function(Directory)? assets,
  })  : _openEngine = openEngine ?? _openLive,
        _storage = storage ?? _defaultStorage,
        _assets = assets ?? ((dir) => InstrumentAssets(target: dir));

  static const clickSlot = 6;

  /// The mascot's spoken lines ([VoiceLines]).
  static const voiceSlot = 7;

  /// How far the bend range in each `.sfz` reaches, in semitones. Only the bầu
  /// widens it (`bend_up=1200`); sfizz's default elsewhere is 2.
  static const bendRange = {InstrumentId.bau: 12.0};
  static const _defaultBendRange = 2.0;

  /// MIDI controller sfizz reads as expression.
  static const expressionCc = 11;

  final SfizzEngine Function() _openEngine;
  final Future<Directory> Function() _storage;
  final InstrumentAssets Function(Directory) _assets;

  final _progress = StreamController<LoadProgress>.broadcast();
  SfizzEngine? _engine;
  Future<void>? _loading;
  int _reverb = 20; // Max's initial value; not audible, see class comment

  /// Start-up progress, ending with a [LoadStage.ready] event.
  Stream<LoadProgress> get progress => _progress.stream;

  /// Last value given to [setReverb].
  int get reverb => _reverb;

  /// The engine once [load] has begun. For tests.
  SfizzEngine? get engine => _engine;

  static SfizzEngine _openLive() {
    logSoundMode();
    if (melobiSoundMuted) return SfizzEngine.openOffline(); // no audio device
    final engine = SfizzEngine.open();
    try {
      engine.start();
    } catch (_) {
      engine.close(); // otherwise the next open() fails: one engine at a time
      rethrow;
    }
    return engine;
  }

  static Future<Directory> _defaultStorage() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/instruments');
  }

  void _emit(LoadStage stage, double fraction) {
    if (!_progress.isClosed) _progress.add(LoadProgress(stage, fraction));
  }

  /// Copies the instruments out of the app on first run, then loads all six
  /// (plus the click) at the same time on other isolates. Safe to call twice.
  @override
  Future<void> load() => _loading ??= _load().catchError((Object e) {
        // Let a later call try again from scratch.
        _engine?.close();
        _engine = null;
        _loading = null;
        throw e;
      });

  Future<void> _load() async {
    _emit(LoadStage.extracting, 0);
    final dir = await _storage();
    final root = await _assets(dir)
        .extract(onProgress: (f) => _emit(LoadStage.extracting, f * 0.5));
    final clickPath = await ClickSound.write(Directory('${dir.path}/click'));

    final engine = _engine = _openEngine();
    var done = 0;
    final total = InstrumentId.values.length + 1;
    Future<void> one(int slot, String path) async {
      await engine.load(slot, path);
      done++;
      _emit(LoadStage.loading, 0.5 + 0.5 * done / total);
    }

    await Future.wait([
      for (final id in InstrumentId.values) one(id.index, '$root/${id.name}.sfz'),
      one(clickSlot, clickPath),
    ]);
    // The voice is a nicety: if it cannot be set up, the app plays on.
    try {
      final voice = await VoiceLines.write(Directory('${dir.path}/voice'));
      if (voice != null) await engine.load(voiceSlot, voice);
    } catch (e) {
      debugPrint('[melobi] voice lines not loaded: $e');
    }
    // Max presets: volume 0 dB; the sliders then set level (see class comment).
    for (final id in InstrumentId.values) {
      setVolume(id, 100);
    }
    setMaster(100);
    _emit(LoadStage.ready, 1);
  }

  @override
  Future<void> dispose() async {
    final loading = _loading;
    if (loading != null) {
      try {
        await loading;
      } catch (_) {
        // The failure was already reported to whoever called load().
      }
    }
    _engine?.close();
    _engine = null;
    _loading = null;
    await _progress.close();
  }

  int _slot(InstrumentId id) => id.index;

  int _logged = 0;

  @override
  void noteOn(InstrumentId id, int midi, int velocity) {
    if (kDebugMode && _logged < 12) {
      _logged++;
      debugPrint('[melobi] noteOn ${id.name} $midi v$velocity '
          '(engine ${_engine == null ? 'MISSING' : 'ok'})');
    }
    _engine?.noteOn(_slot(id), midi, velocity.clamp(1, 127));
  }

  @override
  void noteOff(InstrumentId id, int midi) =>
      _engine?.noteOff(_slot(id), midi);

  @override
  void allNotesOff(InstrumentId id) => _engine?.allOff(_slot(id));

  @override
  void bend(InstrumentId id, double semitones) {
    final range = bendRange[id] ?? _defaultBendRange;
    _engine?.bend(_slot(id), (semitones / range).clamp(-1.0, 1.0));
  }

  /// Max multiplies the sáo's audio by the breath level (linear gain). sfizz's
  /// default CC 11 gain is the square of the CC value, so send the square root.
  @override
  void expression(InstrumentId id, double level) =>
      _engine?.cc(_slot(id), expressionCc, sqrt(level.clamp(0.0, 1.0)));

  @override
  void setVolume(InstrumentId id, int value) =>
      _engine?.setGain(_slot(id), _curve(value, 100));

  @override
  void setMaster(int value) => _engine?.setMaster(_curve(value, 110));

  @override
  void setReverb(int value) => _reverb = value.clamp(0, 127);

  @override
  void say(String lang, String key) {
    final n = VoiceLines.note(lang, key);
    if (n == null) return;
    _engine?.allOff(voiceSlot);
    _engine?.noteOn(voiceSlot, n, 120);
    final secs = VoiceLines.seconds[n] ?? 3;
    _speakingUntil = DateTime.now()
        .add(Duration(milliseconds: (secs * 1000).round()));
  }

  DateTime _speakingUntil = DateTime(0);

  @override
  bool get speaking => DateTime.now().isBefore(_speakingUntil);

  @override
  void suspend() {
    final e = _engine;
    if (e == null) return;
    for (final id in InstrumentId.values) {
      e.allOff(_slot(id));
    }
    e.allOff(voiceSlot);
    e.stop();
  }

  @override
  void resume() {
    if (melobiSoundMuted) return;
    try {
      _engine?.start();
    } catch (e) {
      debugPrint('[melobi] audio did not restart: $e');
    }
  }

  @override
  void click({required bool accent}) => _engine?.noteOn(
      clickSlot,
      accent ? ClickSound.accentNote : ClickSound.beatNote,
      100);

  static double _curve(int value, double unity) {
    final x = value.clamp(0, 127) / unity;
    return x * x;
  }
}
