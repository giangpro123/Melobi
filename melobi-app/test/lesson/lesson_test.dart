import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/lesson/lesson.dart';
import 'package:melobi/core/lesson/segment.dart';

import '../music/fakes.dart';

Segment seg(List<List<int>> beats, {int gap = 4}) => Segment(InstrumentId.bau, [
  for (var i = 0; i < beats.length; i++)
    SegmentBeat(i * gap, beats[i], [for (final s in beats[i]) s + 10]),
]);

void main() {
  group('follow', () {
    test('happy path', () {
      final l = Lesson(
        seg([
          [1],
          [2, 5],
          [3],
        ]),
      );
      final ev = <LessonEvent>[];
      l.events.listen(ev.add);
      expect(l.lit, [11]);
      l.onNote(1);
      expect(l.progress, closeTo(1 / 3, 1e-9));
      expect(l.lit, [12, 15]);
      l.onNote(5);
      expect(l.lit, [12]);
      expect(l.stars, isNull);
      l.onNote(2);
      l.onNote(3);
      expect(l.isDone, isTrue);
      expect(l.stars, 3);
      expect(l.progress, 1);
      expect(l.lit, isEmpty);
      expect(ev, [
        LessonEvent.correct, LessonEvent.correct, LessonEvent.correct,
        LessonEvent.done, //
      ]);
    });

    test('wrong notes count and do not advance', () {
      final l = Lesson(
        seg([
          [1],
          [2],
        ]),
      );
      final ev = <LessonEvent>[];
      l.events.listen(ev.add);
      l.onNote(4);
      expect(l.mistakes, 1);
      expect(l.lit, [11]);
      expect(ev, [LessonEvent.wrong]);
      l.onNote(1);
      l.onNote(2);
      expect(l.stars, 2);
    });

    test('chords in any order; repeated chord note is harmless', () {
      final l = Lesson(
        seg([
          [1, 5, 7],
        ]),
      );
      l.onNote(7);
      l.onNote(7);
      l.onNote(1);
      expect(l.mistakes, 0);
      expect(l.isDone, isFalse);
      l.onNote(5);
      expect(l.isDone, isTrue);
      expect(l.stars, 3);
    });

    test('star thresholds', () {
      int starsFor(int mistakes) {
        final l = Lesson(
          seg([
            [1],
          ]),
        );
        for (var i = 0; i < mistakes; i++) {
          l.onNote(9);
        }
        l.onNote(1);
        return l.stars!;
      }

      expect(
        [
          for (final m in [0, 1, 3, 4, 10]) starsFor(m),
        ],
        [3, 2, 2, 1, 1],
      );
    });

    test('reset starts over', () {
      final l = Lesson(
        seg([
          [1],
        ]),
      );
      l.onNote(9);
      l.onNote(1);
      l.reset();
      expect(l.isDone, isFalse);
      expect(l.mistakes, 0);
      expect(l.stars, isNull);
      expect(l.lit, [11]);
    });
  });

  group('inTime', () {
    // Beats at indices 0, 4, 8; lead 2. Start on band step 30 so beat 0 is
    // due on step 0 (30 + 2 = 32).
    late FakeScheduler clock;
    late Lesson l;
    late List<LessonEvent> ev;
    late double sm;

    void setUp0(List<List<int>> beats) {
      clock = FakeScheduler();
      l = Lesson(seg(beats), mode: LessonMode.inTime, scheduler: clock);
      sm = l.stepMs;
      ev = [];
      l.events.listen(ev.add);
      l.start(30);
    }

    int stepNo = 30;

    test('window is one step (about 163 ms at 92 bpm)', () {
      setUp0([
        [1],
      ]);
      expect(sm, closeTo(163.04, 0.01));
    });

    test('perfect run is 3 stars; announced with a closing ring', () {
      stepNo = 30;
      setUp0([
        [1],
        [2],
        [3],
      ]);
      expect(l.upcoming.single.progress, 0); // announced 2 steps ahead
      clock.advance(sm);
      l.onStep(31);
      stepNo = 31;
      expect(l.upcoming.length, 1);
      expect(l.upcoming.first.progress, closeTo(0.5, 1e-6));
      clock.advance(sm);
      l.onStep(0);
      stepNo = 0;
      expect(l.upcoming.first.progress, 1);
      expect(l.upcoming.first.hittable, isTrue);
      expect(l.lit, [11]);
      l.onNote(1);
      for (final s in [2, 3]) {
        // beats at 4 and 8: advance 4 steps then hit exactly on time
        for (var i = 0; i < 4; i++) {
          clock.advance(sm);
          stepNo = (stepNo + 1) % 32;
          l.onStep(stepNo);
        }
        l.onNote(s);
      }
      expect(l.isDone, isTrue);
      expect(l.stars, 3);
      expect(ev.last, LessonEvent.done);
      expect(l.mistakes, 0);
    });

    test('early and late within the window are good; outside is a miss', () {
      stepNo = 30;
      setUp0([
        [1],
        [2],
        [3],
      ]);
      // beat 0 due at +2 steps. Hit 0.9 step early.
      clock.advance(sm * 1.1);
      l.onNote(1);
      expect(ev, [LessonEvent.correct]);
      // beat 1 due at +6 steps. Hit 0.9 step late.
      clock.advance(sm * (6 - 1.1 + 0.9));
      l.onNote(2);
      expect(ev, [LessonEvent.correct, LessonEvent.correct]);
      expect(l.mistakes, 0);
      // beat 2 due at +10: too late (1.2 steps).
      clock.advance(sm * (10 - 6 - 0.9 + 1.2));
      l.onNote(3);
      // The sweep closes beat 2 as a miss and the lesson is done; the late
      // note is ignored.
      expect(ev.sublist(2), [LessonEvent.miss, LessonEvent.done]);
      expect(l.mistakes, 1);
      expect(l.stars, 2);
    });

    test(
      'too early (before the window) is wrong, then the beat can be hit',
      () {
        stepNo = 30;
        setUp0([
          [1],
        ]);
        clock.advance(sm * 0.5); // 1.5 steps early, outside +-1
        l.onNote(1);
        expect(ev, [LessonEvent.wrong]);
        expect(l.mistakes, 1);
        clock.advance(sm * 1.5); // at due
        l.onNote(1);
        expect(l.stars, 2);
      },
    );

    test('unmatched note is wrong; missing every beat gives 1 star', () {
      stepNo = 30;
      setUp0([
        [1],
        [2],
        [3],
      ]);
      clock.advance(sm * 2);
      l.onNote(7);
      expect(ev, [LessonEvent.wrong]);
      clock.advance(sm * 20);
      l.tick();
      expect(ev.where((e) => e == LessonEvent.miss).length, 3);
      expect(l.isDone, isTrue);
      expect(l.mistakes, 4);
      expect(l.stars, 1);
      expect(l.progress, 1);
    });

    test('chord in time needs all notes; partial hit then miss', () {
      stepNo = 30;
      setUp0([
        [1, 2],
      ]);
      clock.advance(sm * 2);
      l.onNote(2);
      expect(l.upcoming.map((u) => u.step), [1]);
      expect(ev, isEmpty);
      clock.advance(sm * 1.5);
      l.tick();
      expect(ev, [LessonEvent.miss, LessonEvent.done]);
      expect(l.stars, 2);
    });

    test('onStep wraps 31 -> 0 and re-anchors', () {
      stepNo = 30;
      setUp0([
        [1],
      ]);
      clock.advance(sm);
      l.onStep(31);
      clock.advance(sm);
      l.onStep(0);
      l.onNote(1);
      expect(l.stars, 3);
    });

    test('reset needs a new start', () {
      stepNo = 30;
      setUp0([
        [1],
      ]);
      clock.advance(sm * 2);
      l.onNote(1);
      l.reset();
      expect(l.isRunning, isFalse);
      expect(l.upcoming, isEmpty);
      l.start(30);
      expect(l.isRunning, isTrue);
    });
  });
}
