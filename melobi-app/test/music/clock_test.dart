import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/music/clock.dart';

import 'fakes.dart';

void main() {
  test('ticks 0..31 at 15000/bpm ms and wraps', () {
    final s = FakeScheduler();
    final steps = <int>[];
    final c = MusicClock(s, onStep: steps.add, bpm: 100); // 150 ms
    c.start();
    expect(steps, [0]);
    s.advance(149);
    expect(steps, [0]);
    s.advance(1);
    expect(steps, [0, 1]);
    s.advance(150 * 31);
    expect(steps.length, 33);
    expect(steps.last, 0); // wrapped
    expect(steps[31], 31);
  });

  test('stop halts and restart begins at step 0', () {
    final s = FakeScheduler();
    final steps = <int>[];
    final c = MusicClock(s, onStep: steps.add, bpm: 100);
    c.start();
    s.advance(300);
    c.stop();
    s.advance(1000);
    expect(steps, [0, 1, 2]);
    c.start();
    expect(steps.last, 0);
    expect(c.running, isTrue);
  });

  test('tempo change keeps phase and clamps to 60..140', () {
    final s = FakeScheduler();
    final steps = <int>[];
    final c = MusicClock(s, onStep: steps.add, bpm: 100);
    c.start();
    s.advance(100); // between ticks
    c.setBpm(120); // 125 ms: next tick at 0 + 125
    s.advance(24);
    expect(steps, [0]);
    s.advance(1);
    expect(steps, [0, 1]);
    c.setBpm(500);
    expect(c.bpm, 140);
    c.setBpm(1);
    expect(c.bpm, 60);
  });
}
