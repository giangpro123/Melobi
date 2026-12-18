import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/music/touch_maps.dart';
import 'package:melobi/ui/instruments/gong_surface.dart';

int _gong(Offset c) {
  final x = toPixel(c.dx, surfaceWidth), y = toPixel(c.dy, surfaceHeight);
  return (y > gongRowSplit ? gongBottomX : gongTopX).lookup(x);
}

void main() {
  const s = GongSurface();

  test('each mark rings its own gong (index 0 = biggest)', () {
    expect(s.marks, hasLength(6));
    for (var i = 0; i < 6; i++) {
      expect(_gong(s.toCanonical(s.marks[i])!), i, reason: 'mark $i');
    }
  });

  test('anywhere on a gong face rings that gong', () {
    const centres = [
      Offset(990, 475), Offset(586, 502), Offset(231, 513), //
      Offset(854, 157), Offset(602, 157), Offset(356, 159),
    ];
    const radii = [205.0, 170.0, 155.0, 110.0, 112.0, 112.0];
    for (var i = 0; i < 6; i++) {
      for (final d in const [Offset(0.7, 0), Offset(-0.7, 0), Offset(0, 0.7), Offset(0, -0.7)]) {
        final p = centres[i] + d * radii[i];
        expect(_gong(s.toCanonical(p)!), i, reason: 'gong $i at $d');
      }
    }
  });

  test('black ground and corners are not playable', () {
    expect(s.toCanonical(const Offset(1150, 80)), isNull);
    expect(s.toCanonical(const Offset(20, 20)), isNull);
    expect(s.toCanonical(const Offset(480, 330)), isNull);
    expect(s.toCanonical(const Offset(1270, 710)), isNull);
  });
}
