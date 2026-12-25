import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/backend.dart';
import '../../core/lesson/lesson.dart';
import '../../core/lesson/segment.dart';
import '../../core/music/scheduler.dart';
import '../../ui/character/mascot_figure.dart';

/// Where a guided lesson is.
enum LessonPhase {
  /// Round 1: the next spot lights after each right note.
  follow,

  /// Round 1 done: stars, and the choice of a round in time or the stage.
  offerInTime,

  /// Round 2 is starting: the band plays, the first beat is coming.
  countIn,

  /// Round 2: spots light on the beat.
  inTime,

  /// All done: stars, then back to the stage.
  done,
}

/// One guided "help the musician" lesson on an instrument screen: drives a
/// [Lesson] from the backend's notes and steps, and tells the screen what
/// Melobi feels and says. The screen draws [lit] / [upcoming] on the marks.
///
/// Melobi's lines are l10n keys (also the recorded voice lines); the screen
/// turns them into text.
class LessonRun extends ChangeNotifier {
  LessonRun({
    required this.id,
    required this.segment,
    required this.backend,
    this.setBand,
    Scheduler? scheduler,
    this.stepMs = 15000 / 92,
  }) : _scheduler = scheduler ?? SystemScheduler() {
    _startFollow();
    _events = backend?.events.listen(_onBackend);
  }

  final InstrumentId id;
  final Segment segment;
  final MelobiBackend? backend;

  /// Starts or stops the band (the musicians already on stage) for round 2.
  final void Function(bool playing)? setBand;

  final Scheduler _scheduler;
  final double stepMs;

  late Lesson _lesson;
  StreamSubscription<BackendEvent>? _events;
  StreamSubscription<LessonEvent>? _lessonEvents;
  Timer? _moodTimer;
  double _lastOops = -1e9;

  LessonPhase phase = LessonPhase.follow;
  MascotMood mood = MascotMood.happy;

  /// The line Melobi says now (an l10n / voice key), changed by [say].
  String? line;

  /// Bumped every time a line is said, so the same line can be said twice.
  int lineSerial = 0;

  /// Stars from round 1 and (if played) round 2.
  int? followStars, inTimeStars;

  /// The best of both rounds.
  int get stars => math.max(followStars ?? 0, inTimeStars ?? 0);

  LessonMode get mode => _lesson.mode;
  double get progress => _lesson.progress;
  int get mistakes => _lesson.mistakes;
  List<int> get lit => phase == LessonPhase.follow ? _lesson.lit : const [];
  List<UpcomingMark> get upcoming =>
      phase == LessonPhase.inTime ? _lesson.upcoming : const [];

  void say(String key) {
    line = key;
    lineSerial++;
    notifyListeners();
  }

  void _setMood(MascotMood m, {Duration? hold}) {
    _moodTimer?.cancel();
    mood = m;
    notifyListeners();
    if (hold != null) {
      _moodTimer = Timer(hold, () {
        mood = phase == LessonPhase.done || phase == LessonPhase.offerInTime
            ? MascotMood.proud
            : MascotMood.happy;
        notifyListeners();
      });
    }
  }

  void _use(Lesson l) {
    _lessonEvents?.cancel();
    _lesson = l;
    _lessonEvents = l.events.listen(_onLesson);
  }

  void _startFollow() {
    _use(Lesson(segment));
    phase = LessonPhase.follow;
    say('lessonStart');
  }

  /// Round 2: the band starts; the lesson starts on step 30 so its first
  /// beat lands on the band's step 0, after a short count-in.
  void playInTime() {
    if (phase != LessonPhase.offerInTime) return;
    _use(
      Lesson(
        segment,
        mode: LessonMode.inTime,
        scheduler: _scheduler,
        stepMs: stepMs,
      ),
    );
    phase = LessonPhase.countIn;
    _setMood(MascotMood.surprised, hold: const Duration(seconds: 2));
    say('lessonInTimeStart');
    setBand?.call(true);
  }

  /// Called by the screen's ticker in round 2, so missed beats close even
  /// between band steps.
  void tick() {
    if (phase == LessonPhase.inTime) {
      _lesson.tick();
      notifyListeners();
    }
  }

  void _onBackend(BackendEvent e) {
    switch (e) {
      case NoteEvent(:final instrument, :final step, :final velocity)
          when instrument == id && velocity > 0:
        if (phase == LessonPhase.follow || phase == LessonPhase.inTime) {
          _lesson.onNote(step);
          notifyListeners();
        }
      case StepEvent(:final step):
        if (phase == LessonPhase.countIn && step == 30) {
          _lesson.start(30);
          phase = LessonPhase.inTime;
          notifyListeners();
        } else if (phase == LessonPhase.inTime) {
          _lesson.onStep(step);
          notifyListeners();
        }
      default:
    }
  }

  void _onLesson(LessonEvent e) {
    switch (e) {
      case LessonEvent.correct:
        _setMood(MascotMood.cheer, hold: const Duration(milliseconds: 700));
      case LessonEvent.wrong || LessonEvent.miss:
        _setMood(MascotMood.dizzy, hold: const Duration(milliseconds: 1100));
        final now = _scheduler.nowMs;
        if (now - _lastOops > 3500) {
          _lastOops = now;
          say('lessonOops');
        }
      case LessonEvent.done:
        if (phase == LessonPhase.follow) {
          followStars = _lesson.stars;
          phase = LessonPhase.offerInTime;
          _setMood(MascotMood.proud);
          say('lessonInTimeOffer');
        } else {
          inTimeStars = _lesson.stars;
          setBand?.call(false);
          phase = LessonPhase.done;
          _setMood(MascotMood.proud);
          say('lessonDone');
        }
    }
    notifyListeners();
  }

  /// Skips round 2 and finishes.
  void finish() {
    if (phase == LessonPhase.done) return;
    if (phase == LessonPhase.countIn || phase == LessonPhase.inTime) {
      setBand?.call(false);
    }
    phase = LessonPhase.done;
    _setMood(MascotMood.proud);
    say('lessonDone');
  }

  @override
  void dispose() {
    if (phase == LessonPhase.countIn || phase == LessonPhase.inTime) {
      setBand?.call(false);
    }
    _moodTimer?.cancel();
    _events?.cancel();
    _lessonEvents?.cancel();
    _lesson.dispose();
    super.dispose();
  }
}
