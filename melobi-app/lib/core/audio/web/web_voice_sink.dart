import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import '../../backend.dart';
import '../../voice_sink.dart';
import '../instrument_assets.dart' show LoadProgress, LoadStage;
import '../mascot_voice.dart';
import 'sfz.dart';

/// Plays the instruments in the browser with Web Audio, in place of sfizz.
///
/// It reads the same `.sfz` files and samples as the phone app, and follows
/// the same level curves: instrument volume `(v/100)^2`, master `(v/110)^2`,
/// a limiter at the end. Reverb is remembered but not heard, as with sfizz.
///
/// Browsers only start sound after a tap, so the context is resumed on the
/// first pointer press anywhere on the page.
class WebVoiceSink implements VoiceSink, MascotVoice {
  /// [context] is for tests (an offline context); the app opens a live one.
  WebVoiceSink({AssetBundle? bundle, web.BaseAudioContext? context})
    : _bundle = bundle ?? rootBundle,
      _given = context;

  static const _root = 'assets/instruments';

  /// sfizz's envelopes fall by e^-9 over the stated time.
  static const _egRate = 9;

  /// The browser's compressor adds make-up gain (about +0.6 dB with these
  /// settings). This takes it out again, so quiet notes match the phone app.
  static const _limiterTrim = 0.936;

  /// sfizz starts with MIDI volume (CC 7) at 100 of 127, on a square curve.
  static const _midiVolume = 100 * 100 / (127 * 127);

  final AssetBundle _bundle;
  final web.BaseAudioContext? _given;
  final _progress = StreamController<LoadProgress>.broadcast();
  Stream<LoadProgress> get progress => _progress.stream;

  web.BaseAudioContext? _ctx;
  web.AudioContext? _live; // null with an offline context
  web.GainNode? _master;
  final Map<InstrumentId, web.GainNode> _volume = {};
  final Map<InstrumentId, web.GainNode> _expr = {};
  final Map<InstrumentId, SfzInstrument> _inst = {};
  final Map<InstrumentId, List<_Voice>> _voices = {};
  final Map<InstrumentId, double> _bend = {};
  final Map<String, int> _seq = {};
  final Map<String, web.AudioBuffer> _buffers = {};
  final Map<String, int> _rates = {}; // the files' own sample rates
  web.AudioBuffer? _clickHi, _clickLo;
  Future<void>? _loading;

  // ----- set-up -------------------------------------------------------------

  @override
  Future<void> load() => _loading ??= _load().catchError((Object e) {
    // Let a later call try again from scratch.
    _live?.close();
    _live = null;
    _ctx = null;
    _loading = null;
    throw e;
  });

  Future<void> _load() async {
    _emit(LoadStage.loading, 0);
    if (_given == null) _live = web.AudioContext();
    final web.BaseAudioContext ctx = _ctx = _given ?? _live!;
    // Unlock sound on the first press (browsers block it until then). With a
    // finger only the lift counts as a user action; with a mouse, the press.
    final unlock = ((web.Event _) {
      final live = _live;
      // After suspend() the app is hidden; resume() starts the sound again.
      if (live != null && live.state != 'running' && live.state != 'closed') {
        live.resume();
      }
    }).toJS;
    for (final event in ['pointerdown', 'pointerup', 'touchend', 'keydown']) {
      web.document.addEventListener(
        event,
        unlock,
        web.AddEventListenerOptions(capture: true),
      );
    }
    final limiter = ctx.createDynamicsCompressor()
      ..threshold.value = -1
      ..knee.value = 0
      ..ratio.value = 20
      ..attack.value = 0.003
      ..release.value = 0.1;
    final trim = ctx.createGain()
      ..gain.value = _limiterTrim
      ..connect(ctx.destination);
    limiter.connect(trim);
    final level = ctx.createGain()
      ..gain.value = _midiVolume
      ..connect(limiter);
    final master = _master = ctx.createGain()..connect(level);
    for (final id in InstrumentId.values) {
      final vol = _volume[id] = ctx.createGain()..connect(master);
      _expr[id] = ctx.createGain()..connect(vol);
      _voices[id] = [];
      _bend[id] = 0;
    }
    _clickHi = _beep(1800, 0.045, 0.5);
    _clickLo = _beep(1100, 0.04, 0.35);

    // Parse every instrument. The sáo is half of the whole download and the
    // last musician of the story, so the app opens without waiting for it.
    final first = <String>[], later = <String>[];
    final texts = await Future.wait([
      for (final id in InstrumentId.values)
        _bundle.loadString('$_root/${id.name}.sfz'),
    ]);
    for (final id in InstrumentId.values) {
      final text = texts[id.index];
      assert(() {
        final missing = SfzInstrument.unsupported(text);
        if (missing.isNotEmpty) {
          debugPrint('[melobi] ${id.name}.sfz: not on the web: $missing');
        }
        return true;
      }());
      final inst = _inst[id] = SfzInstrument.parse(text);
      (id == InstrumentId.sao ? later : first).addAll({
        for (final r in inst.regions) '$_root/${r.sample}',
      });
    }
    var done = 0;
    await _fetchAll(
      first,
      () => _emit(LoadStage.loading, ++done / first.length),
    );
    // One bad file costs one note; none at all means there is no sound.
    if (_buffers.isEmpty) throw StateError('no samples loaded');
    allLoaded = _fetchAll(later, () {});
    for (final id in InstrumentId.values) {
      setVolume(id, 100);
    }
    setMaster(100);
    _emit(LoadStage.ready, 1);
  }

  /// Completes when the samples left for the background are in too.
  Future<void> allLoaded = Future.value();

  /// Fetches and decodes [paths], twelve at a time, trying each one twice.
  Future<void> _fetchAll(List<String> paths, void Function() onEach) async {
    final queue = paths.reversed.toList();
    Future<void> worker() async {
      while (queue.isNotEmpty && _ctx != null) {
        final path = queue.removeLast();
        for (var attempt = 1; attempt <= 2; attempt++) {
          try {
            _buffers[path] = await _decode(path);
            break;
          } catch (e) {
            debugPrint('[melobi] sample $path, attempt $attempt: $e');
          }
        }
        onEach();
      }
    }

    await Future.wait([for (var i = 0; i < 12; i++) worker()]);
  }

  Future<web.AudioBuffer> _decode(String path) async {
    final data = await _bundle.load(path);
    // decodeAudioData takes the buffer over, so give it its own copy.
    final bytes = Uint8List.fromList(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    // decodeAudioData resamples to the context's rate, but `offset` counts the
    // file's own samples: read that rate from the FLAC header.
    if (bytes.length > 21 && bytes[0] == 0x66 && bytes[1] == 0x4C) {
      _rates[path] = (bytes[18] << 12) | (bytes[19] << 4) | (bytes[20] >> 4);
    }
    return _ctx!.decodeAudioData(bytes.buffer.toJS).toDart;
  }

  web.AudioBuffer _beep(double hz, double seconds, double level) {
    final ctx = _ctx!;
    final rate = ctx.sampleRate;
    final n = (rate * seconds).round();
    final out = Float32List(n);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      final fade = math.exp(-t * 60);
      out[i] = level * fade * math.sin(2 * math.pi * hz * t);
    }
    final b = ctx.createBuffer(1, n, rate);
    b.copyToChannel(out.toJS, 0);
    return b;
  }

  void _emit(LoadStage stage, double f) {
    if (!_progress.isClosed) _progress.add(LoadProgress(stage, f));
  }

  @override
  Future<void> dispose() async {
    await _live?.close().toDart;
    _live = null;
    _ctx = null;
    await _progress.close();
  }

  // ----- notes --------------------------------------------------------------

  @override
  void noteOn(InstrumentId id, int midi, int velocity) {
    final ctx = _ctx, inst = _inst[id];
    if (ctx == null || inst == null) return;
    final vel = velocity.clamp(1, 127);
    final seqKey = '${id.name}:$midi';
    final seq = _seq[seqKey] = (_seq[seqKey] ?? 0) + 1;
    for (final r in inst.regions) {
      if (!r.matches(midi, vel, seq)) continue;
      final buffer = _buffers['$_root/${r.sample}'];
      if (buffer == null) continue;
      _start(id, inst, r, buffer, midi, vel, _rates['$_root/${r.sample}']);
    }
  }

  void _start(
    InstrumentId id,
    SfzInstrument inst,
    SfzRegion r,
    web.AudioBuffer buffer,
    int midi,
    int vel,
    int? fileRate,
  ) {
    final ctx = _ctx!;
    final now = ctx.currentTime;
    final voices = _voices[id]!;
    while (voices.length >= inst.polyphony && voices.isNotEmpty) {
      voices.removeAt(0).release(ctx, 0.02);
    }
    final src = ctx.createBufferSource()..buffer = buffer;
    final semis = midi - r.keycenter + r.transpose + r.tune / 100;
    src.playbackRate.value = math.pow(2, semis / 12).toDouble();
    src.detune.value = _bendCents(id, r);

    final amp = ctx.createGain();
    final level = r.gain * r.velocityGain(vel);
    final g = amp.gain;
    final tA = now + r.attack;
    g.setValueAtTime(r.attack > 0 ? 0 : level, now);
    if (r.attack > 0) g.linearRampToValueAtTime(level, tA);
    final tD = tA + r.hold;
    if (r.decay > 0 && r.sustain < 1) {
      g.setValueAtTime(level, tD);
      g.setTargetAtTime(level * r.sustain, tD, r.decay / _egRate);
    }

    web.AudioNode out = src;
    final cutoff = r.cutoff;
    if (cutoff != null) {
      final f = ctx.createBiquadFilter()
        ..type = r.highpass ? 'highpass' : 'lowpass'
        ..frequency.value = math
            .min(
              cutoff * math.pow(2, r.filVeltrack * vel / 127 / 1200),
              ctx.sampleRate / 2 - 100,
            )
            .toDouble()
        ..Q.value = 0; // in dB here, like the sfz default resonance
      out.connect(f);
      out = f;
    }
    final eqFreq = r.eqFreq;
    if (eqFreq != null && r.eqGain != 0) {
      // Octaves to Q, as in the RBJ cookbook that sfizz follows.
      final w = 2 * math.pi * eqFreq / ctx.sampleRate;
      final x = math.ln2 / 2 * r.eqBandwidth * w / math.sin(w);
      final f = ctx.createBiquadFilter()
        ..type = 'peaking'
        ..frequency.value = eqFreq
        ..gain.value = r.eqGain
        ..Q.value = 1 / (math.exp(x) - math.exp(-x));
      out.connect(f);
      out = f;
    }
    out.connect(amp);
    amp.connect(_expr[id]!);

    final offset = r.offset / (fileRate ?? buffer.sampleRate);
    src.start(now, offset < buffer.duration ? offset : 0);
    final v = _Voice(midi, src, amp, r);
    voices.add(v);
    src.onended = ((web.Event _) {
      voices.remove(v);
      amp.disconnect();
    }).toJS;
  }

  @override
  void noteOff(InstrumentId id, int midi) {
    final ctx = _ctx;
    if (ctx == null) return;
    final voices = _voices[id];
    if (voices == null) return;
    for (final v in voices.where((v) => v.midi == midi).toList()) {
      if (v.region.oneShot) continue; // plays to its end, as in sfizz
      voices.remove(v);
      v.release(ctx, v.region.release);
    }
  }

  @override
  void allNotesOff(InstrumentId id) {
    final ctx = _ctx;
    if (ctx == null) return;
    for (final v in _voices[id] ?? const <_Voice>[]) {
      v.release(ctx, 0.05);
    }
    _voices[id]?.clear();
  }

  double _bendCents(InstrumentId id, SfzRegion r) =>
      (_bend[id] ?? 0).clamp(r.bendDown, r.bendUp) * 100;

  @override
  void bend(InstrumentId id, double semitones) {
    final ctx = _ctx;
    if (ctx == null) return;
    _bend[id] = semitones;
    for (final v in _voices[id] ?? const <_Voice>[]) {
      v.src.detune.setTargetAtTime(
        _bendCents(id, v.region),
        ctx.currentTime,
        0.01,
      );
    }
  }

  @override
  void expression(InstrumentId id, double level) {
    final ctx = _ctx;
    if (ctx == null) return;
    // Linear, as in Max. (The phone app sends sfizz the square root only
    // because sfizz squares the controller again.)
    _glide(_expr[id], level.clamp(0.0, 1.0));
  }

  @override
  void setVolume(InstrumentId id, int value) =>
      _glide(_volume[id], _curve(value, 100));

  @override
  void setMaster(int value) => _glide(_master, _curve(value, 110));

  /// 10 ms smoothing, so a moving slider does not crackle.
  void _glide(web.GainNode? node, double value) {
    final ctx = _ctx;
    if (ctx == null || node == null) return;
    node.gain.setTargetAtTime(value, ctx.currentTime, 0.01);
  }

  int _reverb = 20;
  int get reverb => _reverb;

  @override
  void setReverb(int value) => _reverb = value.clamp(0, 127);

  @override
  void click({required bool accent}) {
    final ctx = _ctx, b = accent ? _clickHi : _clickLo;
    if (ctx == null || b == null) return;
    final src = ctx.createBufferSource()..buffer = b;
    // sfizz plays the click at velocity 100 on its default curve.
    final level = ctx.createGain()..gain.value = 100 * 100 / (127 * 127);
    src.connect(level);
    level.connect(_master!);
    src.start();
  }

  @override
  void suspend() {
    _stopLine();
    for (final id in InstrumentId.values) {
      allNotesOff(id);
    }
    _live?.suspend();
  }

  @override
  void resume() => _live?.resume();

  static double _curve(int value, double unity) {
    final x = value.clamp(0, 127) / unity;
    return x * x;
  }

  // ----- the mascot's voice -------------------------------------------------

  web.AudioBufferSourceNode? _line;
  int _lineCount = 0;

  void _stopLine() {
    _lineCount++; // a line still being decoded will not start
    _line?.stop();
    _line = null;
    _speakingUntil = DateTime(0);
  }

  DateTime _speakingUntil = DateTime(0);

  @override
  bool get speaking => DateTime.now().isBefore(_speakingUntil);

  @override
  void say(String lang, String key) {
    final ctx = _ctx;
    if (ctx == null) return;
    final path = 'assets/voice/$lang/$key.flac';
    _stopLine();
    final mine = _lineCount;
    // Fetching takes a moment the first time: count that as speaking too.
    _speakingUntil = DateTime.now().add(const Duration(seconds: 3));
    () async {
      try {
        final b = _buffers[path] ??= await _decode(path);
        if (mine != _lineCount || _ctx == null) return; // a newer line won
        final src = _line = ctx.createBufferSource()..buffer = b;
        // sfizz plays the lines at velocity 120 on its default curve.
        final level = ctx.createGain()..gain.value = 120 * 120 / (127 * 127);
        src.connect(level);
        level.connect(_master!);
        src.start();
        _speakingUntil = DateTime.now().add(
          Duration(milliseconds: (b.duration * 1000).round()),
        );
      } catch (_) {
        // That line is not recorded: stay quiet.
        if (mine == _lineCount) _speakingUntil = DateTime(0);
      }
    }();
  }
}

class _Voice {
  _Voice(this.midi, this.src, this.amp, this.region);
  final int midi;
  final web.AudioBufferSourceNode src;
  final web.GainNode amp;
  final SfzRegion region;

  void release(web.BaseAudioContext ctx, double seconds) {
    final now = ctx.currentTime;
    final g = amp.gain;
    final t = math.max(seconds, 0.005);
    g.cancelScheduledValues(now);
    g.setValueAtTime(g.value, now);
    g.setTargetAtTime(0, now, t / WebVoiceSink._egRate);
    try {
      src.stop(now + t + 0.05);
    } catch (_) {
      // Already stopped.
    }
  }
}
