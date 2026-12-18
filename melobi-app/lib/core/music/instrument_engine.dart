import '../backend.dart';
import '../voice_sink.dart';
import 'gestures.dart';
import 'loops.dart';
import 'looper.dart';
import 'rec_arm.dart';
import 'scale.dart';
import 'scheduler.dart';

/// Per-instrument constants: the arguments of `nc.sound <id> <base> <ms> <flag>`
/// in Melobi.maxpat.
class InstrumentSpec {
  const InstrumentSpec(this.base, this.noteMs, {this.followsScale = true});

  /// Base MIDI note of scale step 0.
  final int base;

  /// `makenote 100 <ms>`: how long a band note lasts.
  final double noteMs;

  /// The last argument: 0 for trống, whose steps ignore the scale.
  final bool followsScale;
}

const Map<InstrumentId, InstrumentSpec> instrumentSpecs = {
  InstrumentId.bau: InstrumentSpec(60, 600),
  InstrumentId.tranh: InstrumentSpec(48, 800),
  InstrumentId.sao: InstrumentSpec(72, 520),
  InstrumentId.trung: InstrumentSpec(60, 400),
  InstrumentId.trong: InstrumentSpec(36, 300, followsScale: false),
  InstrumentId.gong: InstrumentSpec(36, 1600),
};

/// Bend range of the bầu: `bend_up=1200 bend_down=-1200` cents in bau.sfz, and
/// `nc.bend` outputs -1..1.
const double bauBendSemitones = 12;

/// `nc.sound` with its `nc.looper` and `nc.recarm`, plus the touch handler.
class InstrumentEngine implements GestureHost {
  InstrumentEngine({
    required this.id,
    required this.sink,
    required Scheduler scheduler,
    required this.settings,
    required double Function() stepMs,
    required this.emit,
    required void Function(bool accent) click,
    LoopTable? loops,
  })  : spec = instrumentSpecs[id]!,
        _scheduler = scheduler {
    looper = Looper(
      table: loops ?? LoopTable(),
      scheduler: scheduler,
      stepMs: stepMs,
      onNote: _bandNote,
    );
    recArm = RecArm(
      onRecState: (s) => emit(RecStateEvent(id, s)),
      onCount: (c) => emit(CountEvent(id, c)),
      onClick: click,
      clearLoop: looper.clear,
      setRecording: looper.setRecording,
      selectMine: () => looper.setSource(LoopSource.mine.index),
    );
    handler = createHandler(id, this, scheduler);
  }

  final InstrumentId id;
  final InstrumentSpec spec;
  final VoiceSink sink;
  final Scheduler _scheduler;
  final ScaleSettings settings;
  final void Function(BackendEvent) emit;

  late final Looper looper;
  late final RecArm recArm;
  late final GestureHandler handler;

  /// Per-instrument "free scale" switch (not in the Max patch).
  bool freeScale = false;

  /// Hand-played notes still sounding: step -> the MIDI notes it started
  /// (oldest first). A note-off releases the note that was actually started,
  /// even if the key, scale or free-scale switch changed in between.
  final Map<int, List<int>> _sounding = {};

  /// `makenote` note-offs still waiting, for the band path.
  final List<({int midi, ScheduledTask task})> _bandOffs = [];

  int _midi(int step) => stepToMidi(
        step,
        settings: settings,
        base: spec.base,
        followsScale: spec.followsScale,
        free: freeScale,
      ).clamp(0, 127);

  // ---- inlet 0 of nc.sound: hand-played notes ----

  /// `step velocity` from the touch surface; velocity 0 is a note-off.
  @override
  void note(int step, int velocity) {
    // `t l l`, right outlet first: record and publish note-ons.
    if (velocity > 0) {
      emit(NoteEvent(id, step, velocity));
      looper.recordNote(step, velocity);
    }
    if (velocity > 0) {
      final midi = _midi(step);
      (_sounding[step] ??= []).add(midi);
      sink.noteOn(id, midi, velocity.clamp(1, 127));
    } else {
      final started = _sounding[step];
      if (started == null || started.isEmpty) return; // already flushed
      final midi = started.removeAt(0);
      if (started.isEmpty) _sounding.remove(step);
      sink.noteOff(id, midi);
    }
  }

  /// `nc.flush`: release every hand-played note that is still sounding.
  void flush() {
    for (final notes in _sounding.values) {
      for (final midi in notes) {
        sink.noteOff(id, midi);
      }
    }
    _sounding.clear();
  }

  // ---- inlets 1 and 2: bend and breath ----

  @override
  void bend(double value) => sink.bend(id, value * bauBendSemitones);

  @override
  void breath(double level) => sink.expression(id, level);

  // ---- band notes from the looper ----

  void _bandNote(int step, int velocity) {
    emit(NoteEvent(id, step, velocity));
    final midi = _midi(step);
    sink.noteOn(id, midi, velocity.clamp(1, 127));
    late ({int midi, ScheduledTask task}) entry;
    final task = _scheduler.after(spec.noteMs, () {
      _bandOffs.remove(entry);
      sink.noteOff(id, midi);
    });
    entry = (midi: midi, task: task);
    _bandOffs.add(entry);
  }

  /// `route on`: loop playback gate. Turning off sends `stop` to `makenote`.
  void setOn(bool on) {
    looper.setOn(on);
    if (!on) {
      for (final e in _bandOffs.toList()) {
        e.task.cancel();
        sink.noteOff(id, e.midi);
      }
      _bandOffs.clear();
    }
  }

  void onStep(int step) {
    recArm.onStep(step);
    looper.onStep(step);
  }

  void dispose() {
    handler.dispose();
    looper.dispose();
    for (final e in _bandOffs) {
      e.task.cancel();
    }
    _bandOffs.clear();
  }
}
