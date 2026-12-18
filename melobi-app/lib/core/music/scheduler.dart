import 'dart:async';

/// Handle for something scheduled with [Scheduler.after].
abstract interface class ScheduledTask {
  void cancel();
}

/// The only source of time in the music core. Tests inject a fake one so the
/// clock, the looper and the gestures can be driven without waiting.
abstract interface class Scheduler {
  /// Monotonic time in milliseconds.
  double get nowMs;

  /// Runs [fn] after [ms] milliseconds (0 or less means as soon as possible).
  ScheduledTask after(double ms, void Function() fn);
}

class _TimerTask implements ScheduledTask {
  _TimerTask(this._timer);
  final Timer _timer;
  @override
  void cancel() => _timer.cancel();
}

/// Real-time scheduler backed by a [Stopwatch] and [Timer].
class SystemScheduler implements Scheduler {
  SystemScheduler() {
    _watch.start();
  }

  final Stopwatch _watch = Stopwatch();

  @override
  double get nowMs => _watch.elapsedMicroseconds / 1000.0;

  @override
  ScheduledTask after(double ms, void Function() fn) {
    final micros = ms <= 0 ? 0 : (ms * 1000).round();
    return _TimerTask(Timer(Duration(microseconds: micros), fn));
  }
}
