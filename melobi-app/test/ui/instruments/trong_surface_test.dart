import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/music/touch_maps.dart';
import 'package:melobi/ui/instruments/trong_surface.dart';

int stepAt(TrongSurface s, Offset p) {
  final c = s.toCanonical(p)!;
  final column = trongX.lookup(toPixel(c.dx, surfaceWidth));
  final centre = trongY.lookup(toPixel(c.dy, surfaceHeight));
  return trongStep.lookup(column * 2 + centre);
}

void main() {
  const s = TrongSurface();

  test('every mark gives its intended drum step', () {
    // left centre, left rim, left shell, right shell, right rim, right centre
    const expected = [0, 1, 1, 3, 3, 2];
    expect(s.marks, hasLength(expected.length));
    for (var i = 0; i < expected.length; i++) {
      expect(stepAt(s, s.marks[i]), expected[i], reason: 'mark $i');
    }
  });

  test('zones are what the marks say', () {
    for (var i = 0; i < s.marks.length; i++) {
      expect(s.zoneAt(s.marks[i]), TrongZone.values[i]);
    }
  });

  test('the shell is split in two halves', () {
    expect(stepAt(s, const Offset(300, 200)), 1);
    expect(stepAt(s, const Offset(300, 520)), 1);
    expect(stepAt(s, const Offset(900, 200)), 3);
    expect(stepAt(s, const Offset(900, 520)), 3);
  });

  test('off the drum returns null', () {
    expect(s.toCanonical(const Offset(10, 10)), isNull);
    expect(s.toCanonical(const Offset(640, 40)), isNull);
    expect(s.toCanonical(const Offset(640, 690)), isNull);
    expect(s.toCanonical(const Offset(1270, 400)), isNull);
  });
}
