import '../../ui/instruments/instrument_surface.dart';
import '../backend.dart';
import '../music/touch_maps.dart';

/// The scale step the touch on mark [markIndex] of [id]'s surface plays.
///
/// This is the one place in `lib/core/lesson` that reaches into the surfaces
/// (they only use `dart:ui` geometry types). It goes through
/// `surface.toCanonical(mark)` and then the same funbuff lookups the gesture
/// handlers use, so it cannot drift from what a real touch plays.
///
/// Per instrument (mark index -> step):
/// * bầu: 7 marks, 0..6 left to right.
/// * tranh: 16 marks, 0..15 top string (lowest) to bottom.
/// * sáo: 7 marks, 6..0 left to right (high notes on the left).
/// * t'rưng: 11 marks, 0..10 from the bottom tube up (no step 11+ exists).
/// * trống: 6 marks (zones) -> steps 0, 1, 1, 3, 3, 2. Steps 1 and 3 have two
///   marks each (rim and shell); see [stepToMark] for which one is lit.
/// * cồng chiêng: 6 marks, mark i = gong i.
///
/// Returns null for an index outside the instrument's marks.
int? markStep(InstrumentId id, int markIndex) {
  final surface = InstrumentSurface.of(id);
  final marks = surface.marks;
  if (markIndex < 0 || markIndex >= marks.length) return null;
  final c = surface.toCanonical(marks[markIndex]);
  if (c == null) return null;
  final step = switch (id) {
    InstrumentId.bau => bauX.lookup(toPixel(c.dx, bauWidth)),
    InstrumentId.tranh => tranhY.lookup(toPixel(c.dy, surfaceHeight)),
    InstrumentId.sao => saoX.lookup(toPixel(c.dx, surfaceWidth)),
    InstrumentId.trung => trungY.lookup(toPixel(c.dy, surfaceHeight)),
    InstrumentId.trong => trongStep.lookup(
      trongX.lookup(toPixel(c.dx, surfaceWidth)) * 2 +
          trongY.lookup(toPixel(c.dy, surfaceHeight)),
    ),
    InstrumentId.gong =>
      (toPixel(c.dy, surfaceHeight) > gongRowSplit ? gongBottomX : gongTopX)
          .lookup(toPixel(c.dx, surfaceWidth)),
  };
  return step < 0 ? null : step;
}

/// Every mark that plays each step (a step with no mark is absent).
Map<int, List<int>> marksByStep(InstrumentId id) {
  final out = <int, List<int>>{};
  final n = InstrumentSurface.of(id).marks.length;
  for (var m = 0; m < n; m++) {
    final s = markStep(id, m);
    if (s != null) (out[s] ??= []).add(m);
  }
  return out;
}

/// The mark to light for each step.
///
/// Where a step has two marks (trống steps 1 and 3: drum rim and shell) the
/// shell is lit, being the bigger target for a child; otherwise the first.
///
/// Steps with no mark (not in the result): bầu 7+, tranh 16+, sáo 7+, t'rưng
/// 11+, trống none of 0..3 is missing, gong 6+. Scale steps outside those
/// ranges are unreachable by touch, which is why [Segment.fromLoops] remaps
/// them. (The real loop files use none of them.)
Map<int, int> stepToMark(InstrumentId id) {
  final preferred = switch (id) {
    InstrumentId.trong => const {1: 2, 3: 3},
    _ => const <int, int>{},
  };
  return {
    for (final e in marksByStep(id).entries)
      e.key: preferred[e.key] != null && e.value.contains(preferred[e.key])
          ? preferred[e.key]!
          : e.value.first,
  };
}
