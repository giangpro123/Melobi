
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/music/touch_maps.dart';
import 'package:melobi/ui/instruments/sao_surface.dart';

int _step(Offset c) => saoX.lookup(toPixel(c.dx, surfaceWidth));

double _breath(Offset c) {
  final y = toPixel(c.dy, surfaceHeight);
  return (1.0 + (y - 50) * (0.15 - 1.0) / (260 - 50)).clamp(0.15, 1.0);
}

void main() {
  const s = SaoSurface();

  test('marks play steps 6..0 from left to right', () {
    expect(s.marks, hasLength(7));
    for (var i = 0; i < 7; i++) {
      expect(_step(s.toCanonical(s.marks[i])!), 6 - i, reason: 'mark $i');
    }
  });

  test('anywhere inside a hole zone gives that hole step', () {
    for (var i = 0; i < 7; i++) {
      for (final dx in [-40.0, 0.0, 40.0]) {
        final c = s.toCanonical(s.marks[i] + Offset(dx, 0))!;
        expect(_step(c), 6 - i, reason: 'mark $i dx $dx');
      }
    }
  });

  test('off the playing part returns null', () {
    expect(s.toCanonical(SaoSurface.blowHole), isNull);
    expect(s.toCanonical(const Offset(20, 20)), isNull);
    expect(s.toCanonical(s.marks[3] + const Offset(0, -300)), isNull);
    expect(s.toCanonical(s.marks[3] + const Offset(0, 200)), isNull);
    expect(s.toCanonical(const Offset(1200, 370)), isNull);
  });

  test('breath on the holes is usable, higher above, softer below', () {
    for (final m in s.marks) {
      final b = _breath(s.toCanonical(m)!);
      expect(b, inInclusiveRange(0.5, 0.75));
    }
    final m = s.marks[2];
    final up = _breath(s.toCanonical(m + const Offset(0, -100))!);
    final down = _breath(s.toCanonical(m + const Offset(0, 100))!);
    expect(up, greaterThan(_breath(s.toCanonical(m)!)));
    expect(down, lessThan(_breath(s.toCanonical(m)!)));
    expect(down, greaterThanOrEqualTo(0.15));
  });
}
