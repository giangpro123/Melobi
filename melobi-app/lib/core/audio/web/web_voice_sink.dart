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
  WebVoiceSink({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const _root = 'assets/instruments';

  /// Bend reach per instrument, in semitones (sfizz's default is 2).
  static const _bendRange = {InstrumentId.bau: 12.0};

  final AssetBundle _bundle;
  final _progress = StreamController<LoadProgress>.broadcast();
  Stream<LoadProgress> get progress => _progress.stream;

  web.AudioContext? _ctx;
  web.GainNode? _master;
  final Map<InstrumentId, web.GainNode> _volume = {};
  final Map<InstrumentId, web.GainNode> _expr = {};
  final Map<InstrumentId, SfzInstrument> _inst = {};
  final Map<InstrumentId, List<_Voice>> _voices = {};
  final Map<InstrumentId, double> _bend = {};
  final Map<String, int> _seq = {};
  final Map<String, web.AudioBuffer> _buffers = {};
  web.AudioBuffer? _clickHi, _clickLo;
  Future<void>? _loading;

  // ----- set-up -------------------------------------------------------------

  @override
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    _emit(LoadStage.loading, 0);
    final ctx = _ctx = web.AudioContext();
    // Unlock sound on the first press (browsers block it until then).
    web.document.addEventListener(
      'pointerdown',
      ((web.Event _) {
        if (ctx.state != 'running') ctx.resume();
      }).toJS,
    );
    final limiter = ctx.createDynamicsCompressor()
      ..threshold.value = -1
      ..knee.value = 0
      ..ratio.value = 20
      ..attack.value = 0.003
      ..release.value = 0.1;
    limiter.connect(ctx.destination);
    final master = _master = ctx.createGain()..connect(limiter);
    for (final id in InstrumentId.values) {
      final vol = _volume[id] = ctx.createGain()..connect(master);
      _expr[id] = ctx.createGain()..connect(vol);
      _voices[id] = [];
      _bend[id] = 0;
    }
    _clickHi = _beep(1800, 0.045, 0.5);
    _clickLo = _beep(1100, 0.04, 0.35);

    // Parse every instrument, then fetch and decode all their samples.
    final files = <String>{};
    for (final id in InstrumentId.values) {
      final text = await _bundle.loadString('$_root/${id.name}.sfz');
      final inst = _inst[id] = SfzInstrument.parse(text);
      for (final r in inst.regions) {
        files.add('$_root/${r.sample}');
      }
    }
    var done = 0;
    Future<void> fetch(String path) async {
      try {
        _buffers[path] = await _decode(path);
      } catch (e) {
        debugPrint('[melobi] sample not loaded $path: $e');
      }
      _emit(LoadStage.loading, ++done / files.length);
    }

    // A few at a time, so a phone browser is not flooded.
    final queue = files.toList();
    await Future.wait([
      for (var w = 0; w < 6; w++)
        () async {
          while (queue.isNotEmpty) {
            await fetch(queue.removeLast());
          }
        }(),
    ]);
    for (final id in InstrumentId.values) {
      setVolume(id, 100);
    }
    setMaster(100);
    _emit(LoadStage.ready, 1);
  }

  Future<web.AudioBuffer> _decode(String path) async {
    final data = await _bundle.load(path);
    // decodeAudioData takes the buffer over, so give it its own copy.
    final bytes = Uint8List.fromList(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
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
    await _ctx?.close().toDart;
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
      _start(id, inst, r, buffer, midi, vel);
    }
  }

  void _start(
    InstrumentId id,
    SfzInstrument inst,
    SfzRegion r,
    web.AudioBuffer buffer,
    int midi,
    int vel,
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
    src.detune.value = _bendCents(id);

    final amp = ctx.createGain();
    final level = r.gain * r.velocityGain(vel);
    final g = amp.gain;
    final tA = now + r.attack;
    g.setValueAtTime(r.attack > 0 ? 0 : level, now);
    if (r.attack > 0) g.linearRampToValueAtTime(level, tA);
    final tD = tA + r.hold;
    if (r.decay > 0 && r.sustain < 1) {
      g.setValueAtTime(level, tD);
      g.setTargetAtTime(level * r.sustain, tD, r.decay / 4);
    }

    web.AudioNode out = amp;
    final cutoff = r.cutoff;
    if (cutoff != null) {
      final f = ctx.createBiquadFilter()
        ..type = 'lowpass'
        ..frequency.value = math
            .min(
              cutoff * math.pow(2, r.filVeltrack * vel / 127 / 1200),
              ctx.sampleRate / 2 - 100,
            )
            .toDouble()
        ..Q.value = 0.707;
      src.connect(f);
      f.connect(amp);
    } else {
      src.connect(amp);
    }
    out.connect(_expr[id]!);

    final offset = r.offset / buffer.sampleRate;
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
    final voices = _voices[id]!;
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
    for (final v in _voices[id]!) {
      v.release(ctx, 0.05);
    }
    _voices[id]!.clear();
  }

  double _bendCents(InstrumentId id) {
    final range = _bendRange[id] ?? 2;
    return (_bend[id] ?? 0).clamp(-range, range) * 100;
  }

  @override
  void bend(InstrumentId id, double semitones) {
    final ctx = _ctx;
    if (ctx == null) return;
    _bend[id] = semitones;
    final cents = _bendCents(id);
    for (final v in _voices[id]!) {
      v.src.detune.setTargetAtTime(cents, ctx.currentTime, 0.01);
    }
  }

  @override
  void expression(InstrumentId id, double level) {
    final ctx = _ctx;
    if (ctx == null) return;
    _expr[id]!.gain.setTargetAtTime(
      math.sqrt(level.clamp(0.0, 1.0)),
      ctx.currentTime,
      0.02,
    );
  }

  @override
  void setVolume(InstrumentId id, int value) =>
      _volume[id]?.gain.value = _curve(value, 100);

  @override
  void setMaster(int value) => _master?.gain.value = _curve(value, 110);

  int _reverb = 20;
  int get reverb => _reverb;

  @override
  void setReverb(int value) => _reverb = value.clamp(0, 127);

  @override
  void click({required bool accent}) {
    final ctx = _ctx, b = accent ? _clickHi : _clickLo;
    if (ctx == null || b == null) return;
    final src = ctx.createBufferSource()..buffer = b;
    src.connect(_master!);
    src.start();
  }

  @override
  void suspend() {
    for (final id in InstrumentId.values) {
      allNotesOff(id);
    }
    _ctx?.suspend();
  }

  @override
  void resume() => _ctx?.resume();

  static double _curve(int value, double unity) {
    final x = value.clamp(0, 127) / unity;
    return x * x;
  }

  // ----- the mascot's voice -------------------------------------------------

  web.AudioBufferSourceNode? _line;
  DateTime _speakingUntil = DateTime(0);

  @override
  bool get speaking => DateTime.now().isBefore(_speakingUntil);

  @override
  void say(String lang, String key) {
    final ctx = _ctx;
    if (ctx == null) return;
    final path = 'assets/voice/$lang/$key.flac';
    () async {
      try {
        final b = _buffers[path] ??= await _decode(path);
        _line?.stop();
        final src = _line = ctx.createBufferSource()..buffer = b;
        src.connect(_master!);
        src.start();
        _speakingUntil = DateTime.now().add(
          Duration(milliseconds: (b.duration * 1000).round()),
        );
      } catch (_) {
        // That line is not recorded: stay quiet.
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

  void release(web.AudioContext ctx, double seconds) {
    final now = ctx.currentTime;
    final g = amp.gain;
    final t = math.max(seconds, 0.005);
    g.cancelScheduledValues(now);
    g.setValueAtTime(g.value, now);
    g.setTargetAtTime(0, now, t / 4);
    try {
      src.stop(now + t + 0.05);
    } catch (_) {
      // Already stopped.
    }
  }
}
