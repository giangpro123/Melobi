import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/music/touch_maps.dart';
import 'package:melobi/ui/instruments/bau_surface.dart';

void main() {
  const s = BauSurface();

  test('each printed mark plays its own step, left to right', () {
    final marks = s.marks;
    expect(marks, hasLength(7));
    for (var i = 0; i < marks.length; i++) {
      final c = s.toCanonical(marks[i])!;
      expect(bauX.lookup(toPixel(c.dx, bauWidth)), i, reason: 'mark $i');
    }
  });

  test('a hand coming down above the string still plays; far away does not',
      () {
    final m = s.marks[3];
    expect(s.toCanonical(m + const Offset(0, -150)), isNotNull);
    expect(s.toCanonical(m + const Offset(0, 200)), isNull);
    expect(s.toCanonical(const Offset(20, 100)), isNull);
  });

  test('the rod is not part of the string', () {
    final rod = s.rodRect;
    expect(s.toCanonical(rod.center), isNull);
  });
}
