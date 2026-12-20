import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/music/touch_maps.dart';
import 'package:melobi/ui/instruments/tranh_surface.dart';

int step(Offset c) => tranhY.lookup(toPixel(c.dy, surfaceHeight));

void main() {
  const s = TranhSurface();

  test('sixteen marks play steps 0..15, top string lowest', () {
    final marks = s.marks;
    expect(marks, hasLength(16));
    for (var i = 0; i < 16; i++) {
      expect(step(s.toCanonical(marks[i])!), i, reason: 'mark $i');
    }
  });

  test('a touch anywhere along a string plays that string', () {
    for (var k = 0; k < 16; k++) {
      for (final x in [130.0, 400.0, 800.0, 1140.0]) {
        final p = Offset(x, TranhSurface.stringY(k, x) + 3);
        expect(step(s.toCanonical(p)!), k, reason: 'string $k at x $x');
      }
    }
  });

  test('a swipe down across the strings gives consecutive distinct steps', () {
    const x = 600.0;
    final seen = <int>[];
    for (var y = 190.0; y <= 545; y += 2) {
      final c = s.toCanonical(Offset(x, y));
      if (c == null) continue;
      final st = step(c);
      if (seen.isEmpty || seen.last != st) seen.add(st);
    }
    expect(seen, [for (var i = 0; i < 16; i++) i]);
  });

  test('off the strings returns null', () {
    expect(s.toCanonical(const Offset(600, 40)), isNull);
    expect(s.toCanonical(const Offset(600, 700)), isNull);
    expect(s.toCanonical(const Offset(10, 360)), isNull);
    expect(s.toCanonical(const Offset(1275, 360)), isNull);
  });
}
