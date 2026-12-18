import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/lesson/mark_steps.dart';
import 'package:melobi/core/lesson/segment.dart';
import 'package:melobi/core/music/loops.dart';

LoopTable real(InstrumentId id) => LoopTable.parse(
  File('assets/loops/${id.name}.loops.txt').readAsStringSync(),
);

void main() {
  test('marks map to the expected steps', () {
    List<int?> steps(InstrumentId id, int n) => [
      for (var i = 0; i < n; i++) markStep(id, i),
    ];
    expect(steps(InstrumentId.bau, 7), [0, 1, 2, 3, 4, 5, 6]);
    expect(steps(InstrumentId.tranh, 16), List.generate(16, (i) => i));
    expect(steps(InstrumentId.sao, 7), [6, 5, 4, 3, 2, 1, 0]);
    expect(steps(InstrumentId.trung, 11), List.generate(11, (i) => i));
    expect(steps(InstrumentId.trong, 6), [0, 1, 1, 3, 3, 2]);
    expect(steps(InstrumentId.gong, 6), [0, 1, 2, 3, 4, 5]);
    expect(markStep(InstrumentId.bau, 7), isNull);
    expect(markStep(InstrumentId.bau, -1), isNull);
  });

  test('stepToMark is the inverse; trong lights the shell', () {
    for (final id in InstrumentId.values) {
      for (final e in stepToMark(id).entries) {
        expect(markStep(id, e.value), e.key, reason: '$id');
      }
    }
    expect(stepToMark(InstrumentId.trong), {0: 0, 1: 2, 3: 3, 2: 5});
    expect(stepToMark(InstrumentId.sao)[6], 0);
    expect(marksByStep(InstrumentId.trong)[1], [1, 2]);
  });

  test('every real loop file gives a playable, non-empty segment', () {
    for (final id in InstrumentId.values) {
      for (final src in [LoopSource.a, LoopSource.b]) {
        final seg = Segment.fromLoops(id, real(id), source: src);
        final marks = stepToMark(id);
        expect(seg.isEmpty, isFalse, reason: '$id $src');
        // The only real step without a mark: trung pattern B uses tube 11,
        // the picture has 11 tubes (0..10), so it becomes 10.
        final expected = id == InstrumentId.trung && src == LoopSource.b
            ? {11: 10}
            : <int, int>{};
        expect(seg.remapped, expected, reason: '$id $src');
        var last = -1;
        for (final b in seg.beats) {
          expect(b.index, greaterThan(last));
          last = b.index;
          expect(b.index, inInclusiveRange(0, 31));
          for (var i = 0; i < b.steps.length; i++) {
            expect(marks[b.steps[i]], b.marks[i]);
          }
        }
      }
    }
  });

  test('segment lengths', () {
    final lens = {
      for (final id in InstrumentId.values)
        id.name: Segment.fromLoops(id, real(id)).length,
    };
    // ignore: avoid_print
    print(lens);
  });

  test('chords are grouped (tranh beat 0)', () {
    final seg = Segment.fromLoops(InstrumentId.tranh, real(InstrumentId.tranh));
    expect(seg.beats.first.index, 0);
    expect(seg.beats.first.steps, [0, 5]);
  });

  test('unplayable steps move to the nearest playable one', () {
    final t = LoopTable.parse('0, 9 100;\n1, 7 100 8 100;\n2, 3 0;\n');
    final seg = Segment.fromLoops(InstrumentId.bau, t); // bau has 0..6
    expect(seg.remapped, {9: 6, 7: 6, 8: 6});
    expect(seg.beats.map((b) => b.steps).toList(), [
      [6],
      [6],
    ]);
  });
}
