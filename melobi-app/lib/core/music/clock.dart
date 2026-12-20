import 'scheduler.dart';

/// Port of `p clock` in Melobi.maxpat: `metro 16n` into `counter 0 0 31`.
///
/// The slider gives 0..80 and the patch adds 60, so tempo is 60..140 bpm
/// (default slider 32, 92 bpm). A 16th note lasts `15000 / bpm` ms.
class MusicClock {
  MusicClock(this._scheduler, {required this.onStep, int bpm = defaultBpm})
      : _bpm = bpm.clamp(minBpm, maxBpm);

  static const int minBpm = 60;
  static const int maxBpm = 140;
  static const int defaultBpm = 92;
  static const int stepsPerLoop = 32;

  final Scheduler _scheduler;

  /// Called on every 16th note, with the step 0..31.
  final void Function(int step) onStep;

  int _bpm;
  bool _running = false;
  int _nextStep = 0;
  double _due = 0;
  double _lastTickDue = 0;
  ScheduledTask? _pending;

  int get bpm => _bpm;
  double get stepMs => 15000.0 / _bpm;
  bool get running => _running;

  /// Starts at step 0 immediately, like `metro` after `counter` `set 0`.
  void start() {
    if (_running) return;
    _running = true;
    _nextStep = 0;
    _due = _scheduler.nowMs;
    _tick();
  }

  void stop() {
    if (!_running) return;
    _running = false;
    _pending?.cancel();
    _pending = null;
    _nextStep = 0;
  }

  void setBpm(int bpm) {
    final value = bpm.clamp(minBpm, maxBpm);
    if (value == _bpm) return;
    _bpm = value;
    if (_running) {
      // Keep the phase of the last tick, change only the distance to the next.
      _pending?.cancel();
      _due = _lastTickDue + stepMs;
      _schedule();
    }
  }

  void _schedule() {
    final delay = _due - _scheduler.nowMs;
    _pending = _scheduler.after(delay, _tick);
  }

  void _tick() {
    if (!_running) return;
    final step = _nextStep;
    _nextStep = (step + 1) % stepsPerLoop;
    _lastTickDue = _due;
    _due = _due + stepMs;
    // After a stall (the app suspended, a long frame), don't replay every
    // missed step in a burst: carry on from now.
    if (_due < _scheduler.nowMs - stepMs) _due = _scheduler.nowMs + stepMs;
    _schedule();
    onStep(step);
  }
}
