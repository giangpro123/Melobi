import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/music/loops.dart';
import 'package:melobi/core/music/scale.dart';
import 'package:melobi/core/music/touch_maps.dart';

void main() {
  group('stepToMidi (nc.scale)', () {
    int midi(int step,
            {int base = 60,
            int root = 0,
            ScaleId scale = ScaleId.bac,
            bool follows = true,
            bool free = false}) =>
        stepToMidi(step,
            settings: ScaleSettings()
              ..root = root
              ..scale = scale,
            base: base,
            followsScale: follows,
            free: free);

    test('bac pentatonic climbs through octaves', () {
      expect([for (var s = 0; s < 7; s++) midi(s)],
          [60, 62, 65, 67, 69, 72, 74]);
      expect(midi(10), 84);
    });

    test('nam and tay nguyen tables', () {
      expect([for (var s = 0; s < 5; s++) midi(s, scale: ScaleId.nam)],
          [60, 63, 65, 67, 70]);
      expect([for (var s = 0; s < 5; s++) midi(s, scale: ScaleId.tayNguyen)],
          [60, 64, 65, 67, 71]);
    });

    test('unlocked is chromatic with 12 steps per octave', () {
      expect(midi(13, scale: ScaleId.unlocked), 73);
    });

    test('key roots: D is +2, A is -3, B is -1', () {
      final s = ScaleSettings()..setKey(1);
      expect(s.root, 2);
      s.setKey(5);
      expect(s.root, -3);
      s.setKey(6);
      expect(s.root, -1);
      expect(midi(0, root: 2), 62);
    });

    test('drums ignore scale, key and base', () {
      expect(midi(2, base: 36, root: 7, scale: ScaleId.nam, follows: false),
          38);
    });

    test('free scale reads steps as semitones but keeps the key', () {
      expect(midi(2, free: true, root: 2), 64);
      expect(midi(2, free: true, follows: false), 38);
    });
  });

  group('LoopTable', () {
    test('parses chords and merges repeated keys', () {
      final t = LoopTable.parse('0, 0 108 5 108;\n2, 2 78;\n2, 3 80;\n');
      expect(t.lookup(0).length, 2);
      expect(t.lookup(0)[1], (step: 5, velocity: 108));
      expect(t.lookup(2).map((e) => e.step), [2, 3]);
      expect(t.lookup(1), isEmpty);
    });

    test('removeRange clears 64..95 only', () {
      final t = LoopTable()
        ..merge(63, 1, 1)
        ..merge(64, 1, 1)
        ..merge(95, 1, 1)
        ..merge(96, 1, 1);
      t.removeRange(64, 32);
      expect(t.keys, [63, 96]);
    });

    test('the shipped pattern files match Melobi/*.loops.txt', () {
      for (final id in InstrumentId.values) {
        final copy = File('assets/loops/${id.name}.loops.txt');
        final original = File('../Melobi/${id.name}.loops.txt');
        final text = copy.readAsStringSync();
        if (original.existsSync()) {
          expect(text, original.readAsStringSync(), reason: id.name);
        }
        final t = LoopTable.parse(text);
        expect(t.isEmpty, isFalse, reason: id.name);
        // Presets only: indices 0..63, steps in range, velocities 1..127.
        for (final k in t.keys) {
          expect(k, inInclusiveRange(0, 63), reason: '${id.name} $k');
          for (final n in t.lookup(k)) {
            expect(n.velocity, inInclusiveRange(1, 127));
          }
        }
      }
      expect(LoopTable.parse(File('assets/loops/tranh.loops.txt').readAsStringSync()).lookup(0).length,
          2);
    });
  });

  group('FunBuff touch maps', () {
    test('lookup returns the value at the greatest key <= x', () {
      expect(bauX.lookup(0), 0);
      expect(bauX.lookup(133), 0);
      expect(bauX.lookup(134), 1);
      expect(bauX.lookup(459), 6);
      expect(tranhY.lookup(44), -1);
      expect(tranhY.lookup(45), 0);
      expect(tranhY.lookup(260), -1);
      expect(saoX.lookup(0), 6);
      expect(saoX.lookup(400), 0);
      expect(trongStep.lookup(7), 2);
    });

    test('toPixel truncates like Max int', () {
      expect(toPixel(0.999, 540), 539);
      expect(toPixel(0.5, 304), 152);
    });
  });
}
