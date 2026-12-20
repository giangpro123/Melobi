import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/max/osc.dart';

Uint8List b(List<int> l) => Uint8List.fromList(l);

void main() {
  group('encode', () {
    test('int32 message, exact bytes (OSC 1.0 spec layout)', () {
      expect(
        OscMessage('/band/step', [5]).encode(),
        b([
          ...'/band/step'.codeUnits, 0, 0, // 10 chars + 2 NUL = 12
          ...','.codeUnits, ...'i'.codeUnits, 0, 0, // ",i" padded to 4
          0, 0, 0, 5,
        ]),
      );
    });

    test('float32, string and blob', () {
      final m = OscMessage('/a', [0.5, 'hi', b([1, 2, 3])]);
      expect(
        m.encode(),
        b([
          ...'/a'.codeUnits, 0, 0,
          ...',fsb'.codeUnits, 0, 0, 0, 0,
          0x3f, 0, 0, 0, // 0.5f
          ...'hi'.codeUnits, 0, 0,
          0, 0, 0, 3, 1, 2, 3, 0,
        ]),
      );
    });

    test('negative int and no-argument message', () {
      expect(OscMessage('/x', [-1]).encode().sublist(8), b([255, 255, 255, 255]));
      expect(OscMessage('/ab').encode(),
          b([...'/ab'.codeUnits, 0, ...','.codeUnits, 0, 0, 0]));
    });

    test('rejects unsupported argument types', () {
      expect(() => OscMessage('/x', [true]).encode(), throwsArgumentError);
    });
  });

  group('round trip', () {
    test('mixed arguments survive', () {
      final m = OscMessage('/gong/touch', [0.25, 0.75, 3, 1, 'x', b([9, 8, 7, 6])]);
      final d = OscMessage.decode(m.encode());
      expect(d.address, '/gong/touch');
      expect(d.args[0], 0.25);
      expect(d.args[1], 0.75);
      expect(d.args.sublist(2, 5), [3, 1, 'x']);
      expect(d.args[5], b([9, 8, 7, 6]));
    });

    test('utf8 strings and padding at every length', () {
      for (var n = 0; n < 9; n++) {
        final s = 'é' * n;
        final enc = OscMessage('/s', [s]).encode();
        expect(enc.length % 4, 0);
        expect(OscMessage.decode(enc).args, [s]);
      }
    });
  });

  group('decode', () {
    test('bundles flatten, nested too', () {
      final m1 = OscMessage('/band/step', [1]).encode();
      final m2 = OscMessage('/bau/note', [3, 100]).encode();
      Uint8List elem(Uint8List m) =>
          b([0, 0, 0, m.length, ...m]);
      final inner = b([...'#bundle'.codeUnits, 0, ...List.filled(7, 0), 1, ...elem(m2)]);
      final outer = b([
        ...'#bundle'.codeUnits, 0, ...List.filled(7, 0), 1,
        ...elem(m1),
        0, 0, 0, inner.length, ...inner,
      ]);
      expect(decodeOscPacket(outer).map((m) => m.address),
          ['/band/step', '/bau/note']);
    });

    test('Max style type tags T F', () {
      final raw = b([...'/x'.codeUnits, 0, 0, ...',TF'.codeUnits, 0]);
      expect(OscMessage.decode(raw).args, [1, 0]);
    });

    test('garbage throws OscFormatException', () {
      expect(() => decodeOscPacket(b([])), throwsA(isA<OscFormatException>()));
      expect(() => decodeOscPacket(b([1, 2, 3, 4])),
          throwsA(isA<OscFormatException>()));
      final trunc = OscMessage('/x', [1]).encode().sublist(0, 9);
      expect(() => decodeOscPacket(trunc), throwsA(isA<OscFormatException>()));
    });
  });
}
