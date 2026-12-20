import 'loops.dart';
import 'scheduler.dart';

/// Port of `nc.looper`.
class Looper {
  Looper({
    required this.table,
    required this.scheduler,
    required this.stepMs,
    required this.onNote,
  });

  /// `pipe 0 0 0 130`: recorded notes are stored this long after they were
  /// played, so a note rounded forward to the next step is not heard twice.
  static const double storeDelayMs = 130;

  static const int mineBase = 64;
  static const int loopSteps = 32;

  /// Replaced when the pattern files finish loading.
  LoopTable table;
  final Scheduler scheduler;

  /// Current length of a 16th note in ms (`!/ 15000.` on `nc.tempo`).
  final double Function() stepMs;

  /// `coll` output, one call per (step, velocity) pair.
  final void Function(int step, int velocity) onNote;

  bool _on = false;
  int _src = 0;
  bool _recording = false;
  int _lastStep = 0;
  double _lastStepMs = 0;
  final List<ScheduledTask> _pendingStores = [];

  bool get isOn => _on;
  bool get isRecording => _recording;
  int get source => _src;

  /// `on 0/1`: gate on `nc.step`.
  void setOn(bool on) => _on = on;

  /// `src 0/1/2`: takes effect on the next step (cold inlet).
  void setSource(int src) => _src = src.clamp(0, 2);

  /// `rec 0/1`: gate on the notes coming from the touch surface.
  void setRecording(bool on) => _recording = on;

  /// `clear`: `uzi 32 64` -> `remove 64..95`.
  void clear() => table.removeRange(mineBase, loopSteps);

  /// `r nc.step`.
  void onStep(int step) {
    _lastStep = step;
    _lastStepMs = scheduler.nowMs;
    if (!_on) return;
    for (final n in table.lookup(step + _src * loopSteps)) {
      onNote(n.step, n.velocity);
    }
  }

  /// A note played by hand (inlet 1). Ignored unless recording.
  ///
  /// Quantised to the nearest 16th: more than half a step after the last tick
  /// rounds up to the next one. Stored at `64 + (step % 32)`.
  void recordNote(int step, int velocity) {
    if (!_recording) return;
    final elapsed = scheduler.nowMs - _lastStepMs;
    final late = elapsed / stepMs() > 0.5 ? 1 : 0;
    final index = mineBase + (_lastStep + late) % loopSteps;
    late ScheduledTask task;
    task = scheduler.after(storeDelayMs, () {
      _pendingStores.remove(task);
      table.merge(index, step, velocity);
    });
    _pendingStores.add(task);
  }

  void dispose() {
    for (final t in _pendingStores) {
      t.cancel();
    }
    _pendingStores.clear();
  }
}
