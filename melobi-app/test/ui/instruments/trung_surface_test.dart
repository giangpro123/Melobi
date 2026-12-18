import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/music/touch_maps.dart';
import 'package:melobi/ui/instruments/trung_surface.dart';

int _step(Offset c) => trungY.lookup(toPixel(c.dy, surfaceHeight));

int _velocity(Offset c) {
  final dx = (toPixel(c.dx, surfaceWidth) - 220).abs();
  return (120 + dx * (60 - 120) / 320).truncate();
}

void main() {
  const s = TrungSurface();

  test('each mark plays its own step, lowest (longest, bottom) first', () {
    final marks = s.marks;
    expect(marks, hasLength(11));
    for (var i = 0; i < marks.length; i++) {
      expect(_step(s.toCanonical(marks[i])!), i, reason: 'mark $i');
    }
    // Higher on the picture is higher in pitch.
    for (var i = 1; i < marks.length; i++) {
      expect(marks[i].dy, lessThan(marks[i - 1].dy));
    }
  });

  test('velocity is strongest at the mark and softer at its ends', () {
    for (final m in s.marks) {
      final centre = _velocity(s.toCanonical(m)!);
      expect(centre, 120);
      final end = _velocity(s.toCanonical(m + const Offset(-90, 0))!);
      expect(end, lessThan(centre));
    }
  });

  test('the gap between tubes still plays the nearer tube', () {
    final a = s.marks[3], b = s.marks[4];
    final nearA = Offset(a.dx, a.dy + (b.dy - a.dy) * 0.4);
    expect(_step(s.toCanonical(nearA)!), 3);
    final nearB = Offset(a.dx, a.dy + (b.dy - a.dy) * 0.6);
    expect(_step(s.toCanonical(nearB)!), 4);
  });

  test('off the instrument returns null', () {
    expect(s.toCanonical(const Offset(100, 100)), isNull);
    expect(s.toCanonical(const Offset(1200, 700)), isNull);
    expect(s.toCanonical(const Offset(640, 1200)), isNull);
    // Right of a short tube's end, level with it.
    expect(s.toCanonical(const Offset(1000, 300)), isNull);
    // Left of the longest tube.
    expect(s.toCanonical(const Offset(300, 820)), isNull);
  });
}
