import '../backend.dart';
import '../music/loops.dart';
import 'mark_steps.dart';

/// One beat of a segment: a 16th (0..31) with the steps to play there
/// (several = a chord) and the surface mark that shows each step.
class SegmentBeat {
  const SegmentBeat(this.index, this.steps, this.marks);

  /// 16th within the 2 bars, 0..31.
  final int index;

  /// Scale steps, ascending, no duplicates.
  final List<int> steps;

  /// Mark index for each of [steps] (same order).
  final List<int> marks;

  @override
  String toString() => 'SegmentBeat($index, $steps)';
}

/// A band pattern as a lesson: the notes a child plays, in order.
class Segment {
  const Segment(this.id, this.beats, {this.remapped = const {}});

  /// Notes of [source] for [id], taken from [table] (velocity 0 and empty
  /// indices skipped, chords grouped).
  ///
  /// Steps without a mark on the surface (the surface cannot play them) are
  /// moved to the nearest step that has one (ties go to the lower step), so
  /// the lesson stays playable; [remapped] records `from -> to`. If two steps
  /// of a chord collapse onto one, it plays once.
  ///
  /// [stepMarks] overrides the step -> mark table (tests only).
  factory Segment.fromLoops(
    InstrumentId id,
    LoopTable table, {
    LoopSource source = LoopSource.a,
    Map<int, int>? stepMarks,
  }) {
    final marks = stepMarks ?? stepToMark(id);
    final playable = marks.keys.toList()..sort();
    final base = switch (source) {
      LoopSource.a => 0,
      LoopSource.b => 32,
      LoopSource.mine => 64,
    };
    final remapped = <int, int>{};
    int fit(int step) {
      if (marks.containsKey(step)) return step;
      var best = playable.first;
      for (final p in playable) {
        if ((p - step).abs() < (best - step).abs()) best = p;
      }
      remapped[step] = best;
      return best;
    }

    final beats = <SegmentBeat>[];
    for (var i = 0; i < 32; i++) {
      final steps = {
        for (final n in table.lookup(base + i))
          if (n.velocity > 0) fit(n.step),
      }.toList()..sort();
      if (steps.isEmpty) continue;
      beats.add(SegmentBeat(i, steps, [for (final s in steps) marks[s]!]));
    }
    return Segment(id, beats, remapped: remapped);
  }

  final InstrumentId id;
  final List<SegmentBeat> beats;

  /// Steps that were not playable and what they became.
  final Map<int, int> remapped;

  int get length => beats.length;
  bool get isEmpty => beats.isEmpty;
}
