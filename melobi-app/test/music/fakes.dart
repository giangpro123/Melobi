import 'package:melobi/core/backend.dart';
import 'package:melobi/core/local_backend.dart';
import 'package:melobi/core/music/scheduler.dart';
import 'package:melobi/core/voice_sink.dart';

class _FakeTask implements ScheduledTask {
  _FakeTask(this.at, this.fn, this.seq);
  final double at;
  final void Function() fn;
  final int seq;
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
}

/// Virtual time: nothing runs until [advance] is called.
class FakeScheduler implements Scheduler {
  double _now = 0;
  int _seq = 0;
  final List<_FakeTask> _tasks = [];

  @override
  double get nowMs => _now;

  @override
  ScheduledTask after(double ms, void Function() fn) {
    final t = _FakeTask(_now + (ms < 0 ? 0 : ms), fn, _seq++);
    _tasks.add(t);
    return t;
  }

  /// The thread was blocked (or the app suspended) for [ms]: time moves on
  /// without anything running.
  void stall(double ms) => _now += ms;

  /// Runs everything due within the next [ms] and leaves time at the end.
  void advance(double ms) {
    final end = _now + ms;
    while (true) {
      _tasks.removeWhere((t) => t.cancelled);
      _FakeTask? next;
      for (final t in _tasks) {
        if (t.at <= end &&
            (next == null ||
                t.at < next.at ||
                (t.at == next.at && t.seq < next.seq))) {
          next = t;
        }
      }
      if (next == null) break;
      _tasks.remove(next);
      if (next.at > _now) _now = next.at;
      next.fn();
    }
    _now = end;
  }
}

/// Records everything the engine asks the audio layer to do.
class FakeSink implements VoiceSink {
  final List<String> log = [];

  @override
  void suspend() => log.add('suspend');

  @override
  void resume() => log.add('resume');
  final Map<InstrumentId, int> volume = {};
  int? master;
  int? reverb;
  int loads = 0;

  List<String> where(String prefix) =>
      log.where((e) => e.startsWith(prefix)).toList();

  @override
  Future<void> load() async => loads++;
  @override
  Future<void> dispose() async => log.add('dispose');
  @override
  void noteOn(InstrumentId id, int midi, int velocity) =>
      log.add('on ${id.name} $midi $velocity');
  @override
  void noteOff(InstrumentId id, int midi) => log.add('off ${id.name} $midi');
  @override
  void allNotesOff(InstrumentId id) => log.add('alloff ${id.name}');
  @override
  void bend(InstrumentId id, double semitones) =>
      log.add('bend ${id.name} ${semitones.toStringAsFixed(2)}');
  @override
  void expression(InstrumentId id, double level) =>
      log.add('expr ${id.name} ${level.toStringAsFixed(2)}');
  @override
  void setVolume(InstrumentId id, int value) => volume[id] = value;
  @override
  void setMaster(int value) => master = value;
  @override
  void setReverb(int value) => reverb = value;
  @override
  void click({required bool accent}) => log.add('click $accent');
}

/// Pattern text for tests, instead of the asset bundle.
Future<String> fakeLoops(InstrumentId id) async =>
    '0, 2 108;\n4, 4 94 5 90;\n32, 1 100;\n';

class Rig {
  Rig() {
    backend = LocalBackend(
        sink: sink, scheduler: clock, loopLoader: fakeLoops);
    backend.events.listen(events.add);
  }
  final FakeScheduler clock = FakeScheduler();
  final FakeSink sink = FakeSink();
  late final LocalBackend backend;
  final List<BackendEvent> events = [];

  Future<Rig> started() async {
    await backend.start();
    return this;
  }

  /// One 16th note at 92 bpm is 15000 / 92 ms.
  double get stepMs => 15000.0 / 92;
}

TouchPoint at(TouchPhase phase, double x, double y, {int finger = 0}) =>
    TouchPoint(finger, phase, x, y);

/// Normalised coordinate of a pixel on a surface of [size] (centre of pixel).
double px(int pixel, int size) => (pixel + 0.5) / size;
