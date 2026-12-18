import 'dart:async';

import '../music/scheduler.dart';
import 'segment.dart';

enum LessonMode { follow, inTime }

/// What just happened.
enum LessonEvent {
  /// A beat was completed (all its notes hit).
  correct,

  /// A note that is not needed now (a mistake).
  wrong,

  /// inTime only: a beat passed its window unfinished (a mistake).
  miss,

  /// The segment is finished; read [Lesson.stars].
  done,
}

/// A beat announced in inTime mode.
class UpcomingMark {
  const UpcomingMark({
    required this.beat,
    required this.mark,
    required this.step,
    required this.progress,
    required this.hittable,
  });

  /// Index into the segment's beats.
  final int beat;
  final int mark;
  final int step;

  /// 0 when announced, 1 when due (a ring closing on the mark).
  final double progress;

  /// Inside the +-1 step window right now.
  final bool hittable;
}

enum _Phase { idle, running, done }

/// The "help the musician" lesson. Pure Dart, driven by calls.
///
/// follow: no clock. [lit] shows the marks still needed in the current beat.
/// inTime: call [start] on a band step boundary, then feed every band step to
/// [onStep]; notes go to [onNote]. Time comes from [scheduler].nowMs; one
/// step lasts [stepMs] and a beat is hittable within +-[windowSteps] steps.
class Lesson {
  Lesson(
    this.segment, {
    this.mode = LessonMode.follow,
    this.scheduler,
    this.stepMs = 15000 / 92,
    this.leadSteps = 2,
    this.windowSteps = 1.0,
  }) : assert(
         mode == LessonMode.follow || scheduler != null,
         'inTime needs a scheduler',
       ) {
    if (segment.isEmpty) throw ArgumentError('empty segment');
    reset();
  }

  final Segment segment;
  final LessonMode mode;
  final Scheduler? scheduler;

  /// Duration of one 16th, ms (15000 / bpm).
  final double stepMs;
  final int leadSteps;
  final double windowSteps;

  final StreamController<LessonEvent> _events =
      StreamController<LessonEvent>.broadcast(sync: true);
  Stream<LessonEvent> get events => _events.stream;

  _Phase _phase = _Phase.idle;
  int _mistakes = 0;
  int? _stars;

  // follow
  int _current = 0;
  final Set<int> _needed = {};

  // inTime
  late List<Set<int>> _remaining;
  late List<bool> _resolved;
  int _resolvedCount = 0;
  int _anchorStep = 0; // unwrapped band step at the anchor
  double _anchorMs = 0;
  int _lastStep = 0;
  int _firstDue = 0; // unwrapped step at which beat index 0 is due

  double get _windowMs => stepMs * windowSteps;

  int get mistakes => _mistakes;

  /// Null until the lesson is done.
  int? get stars => _stars;
  bool get isDone => _phase == _Phase.done;
  bool get isRunning => _phase == _Phase.running;

  /// 0..1: beats finished (completed or missed) over all beats.
  double get progress {
    if (_phase == _Phase.done) return 1;
    final n = segment.length;
    return (mode == LessonMode.follow ? _current : _resolvedCount) / n;
  }

  /// The beat being played (follow), or the oldest unresolved one (inTime).
  int get currentBeat {
    if (mode == LessonMode.follow) return _current;
    final i = _resolved.indexOf(false);
    return i < 0 ? segment.length : i;
  }

  /// Marks to show now: follow = still needed in the current beat; inTime =
  /// marks of beats inside their window.
  List<int> get lit {
    if (_phase != _Phase.running) return const [];
    if (mode == LessonMode.follow) {
      final b = segment.beats[_current];
      return [
        for (var i = 0; i < b.steps.length; i++)
          if (_needed.contains(b.steps[i])) b.marks[i],
      ];
    }
    return [
      for (final u in upcoming)
        if (u.hittable) u.mark,
    ];
  }

  /// inTime: announced beats (marks still to hit), soonest first.
  List<UpcomingMark> get upcoming {
    if (mode != LessonMode.inTime || _phase != _Phase.running) return const [];
    final now = scheduler!.nowMs;
    final lead = leadSteps * stepMs;
    final out = <UpcomingMark>[];
    for (var k = 0; k < segment.length; k++) {
      if (_resolved[k]) continue;
      final due = _dueMs(k);
      if (now < due - lead) break; // later beats are even later
      final b = segment.beats[k];
      final hittable = (now - due).abs() <= _windowMs;
      final progress = ((now - (due - lead)) / lead).clamp(0.0, 1.0);
      for (var i = 0; i < b.steps.length; i++) {
        if (!_remaining[k].contains(b.steps[i])) continue;
        out.add(
          UpcomingMark(
            beat: k,
            mark: b.marks[i],
            step: b.steps[i],
            progress: progress,
            hittable: hittable,
          ),
        );
      }
    }
    return out;
  }

  void reset() {
    _phase = mode == LessonMode.follow ? _Phase.running : _Phase.idle;
    _mistakes = 0;
    _stars = null;
    _current = 0;
    _needed
      ..clear()
      ..addAll(segment.beats.first.steps);
    _remaining = [
      for (final b in segment.beats) {...b.steps},
    ];
    _resolved = List.filled(segment.length, false);
    _resolvedCount = 0;
  }

  /// inTime: begin on band step [step] (0..31), which must be a step
  /// boundary the caller just received. Beat index k is due at
  /// `step + leadSteps + k`, so to line up with the looping band start at
  /// `(32 - leadSteps) % 32`: beat 0 then sounds on the band's step 0.
  void start(int step) {
    assert(mode == LessonMode.inTime);
    reset();
    _phase = _Phase.running;
    _anchorStep = step;
    _lastStep = step;
    _anchorMs = scheduler!.nowMs;
    _firstDue = step + leadSteps;
  }

  double _dueMs(int k) =>
      _anchorMs + (_firstDue + segment.beats[k].index - _anchorStep) * stepMs;

  /// inTime: the band reached 16th [step] (0..31).
  void onStep(int step) {
    if (mode != LessonMode.inTime || _phase != _Phase.running) return;
    _anchorStep += (step - _lastStep) % 32;
    _lastStep = step;
    _anchorMs = scheduler!.nowMs;
    _sweep();
  }

  /// inTime: close beats whose window has passed (also run by [onStep] and
  /// [onNote]); call it from a ticker if steps may stall.
  void tick() {
    if (mode == LessonMode.inTime && _phase == _Phase.running) _sweep();
  }

  void _sweep() {
    final now = scheduler!.nowMs;
    for (var k = 0; k < segment.length; k++) {
      if (_resolved[k]) continue;
      if (now > _dueMs(k) + _windowMs) {
        _resolved[k] = true;
        _resolvedCount++;
        _mistakes++;
        _events.add(LessonEvent.miss);
      } else {
        break; // beats are in due order
      }
    }
    _checkDone();
  }

  /// The child played [step] (note-on only; ignore velocity 0 upstream).
  void onNote(int step) {
    if (_phase != _Phase.running) return;
    if (mode == LessonMode.follow) {
      _followNote(step);
    } else {
      _inTimeNote(step);
    }
  }

  void _followNote(int step) {
    if (_needed.remove(step)) {
      if (_needed.isNotEmpty) return;
      _current++;
      _events.add(LessonEvent.correct);
      if (_current >= segment.length) {
        _finish();
      } else {
        _needed
          ..clear()
          ..addAll(segment.beats[_current].steps);
      }
    } else if (segment.beats[_current].steps.contains(step)) {
      // A chord note already hit: harmless.
    } else {
      _mistakes++;
      _events.add(LessonEvent.wrong);
    }
  }

  void _inTimeNote(int step) {
    _sweep();
    if (_phase != _Phase.running) {
      return;
    }
    final now = scheduler!.nowMs;
    int? best;
    var bestDt = double.infinity;
    for (var k = 0; k < segment.length; k++) {
      if (_resolved[k] || !_remaining[k].contains(step)) continue;
      final dt = (now - _dueMs(k)).abs();
      if (dt <= _windowMs && dt < bestDt) {
        best = k;
        bestDt = dt;
      }
    }
    if (best == null) {
      _mistakes++;
      _events.add(LessonEvent.wrong);
      return;
    }
    _remaining[best].remove(step);
    if (_remaining[best].isEmpty) {
      _resolved[best] = true;
      _resolvedCount++;
      _events.add(LessonEvent.correct);
      _checkDone();
    }
  }

  void _checkDone() {
    if (_phase == _Phase.running && _resolvedCount >= segment.length) {
      _finish();
    }
  }

  void _finish() {
    _phase = _Phase.done;
    _stars = _mistakes == 0 ? 3 : (_mistakes <= 3 ? 2 : 1);
    _events.add(LessonEvent.done);
  }

  void dispose() => _events.close();
}
