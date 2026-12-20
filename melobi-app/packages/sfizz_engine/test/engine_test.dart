// Runs the real native engine on a computer, without a sound device.
//
//   tool/build_native.sh host
//   SFIZZ_ENGINE_LIBRARY=build/native/host/libsfizz_engine.dylib flutter test
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sfizz_engine/sfizz_engine.dart';

const rate = 48000;
final melobi = Directory('../../../Melobi').absolute.path;

double rms(Float32List s, [int from = 0, int? to]) {
  final end = to ?? s.length;
  var sum = 0.0;
  for (var i = from; i < end; i++) {
    sum += s[i] * s[i];
  }
  return sqrt(sum / (end - from));
}

/// Strongest repeat rate of the left channel between [low] and [high] Hz.
double pitch(Float32List s, int from, int frames, double low, double high) {
  var best = 0.0;
  final scores = <int, double>{};
  for (var lag = rate ~/ high; lag <= rate ~/ low; lag++) {
    var a = 0.0, b = 0.0, c = 0.0;
    for (var i = from; i < from + frames; i++) {
      final x = s[2 * i], y = s[2 * (i + lag)];
      a += x * y;
      b += x * x;
      c += y * y;
    }
    scores[lag] = a / sqrt(b * c + 1e-12);
    best = max(best, scores[lag]!);
  }
  // The shortest lag close to the best avoids landing an octave too low.
  return rate / scores.entries.firstWhere((e) => e.value > best * 0.97).key;
}

void main() {
  final skip = Platform.environment.containsKey('SFIZZ_ENGINE_LIBRARY')
      ? null
      : 'set SFIZZ_ENGINE_LIBRARY to a desktop build';

  // One note inside each instrument's range, as the Max patch would send.
  const notes = {
    'bau': 76,
    'tranh': 60,
    'sao': 76,
    'trung': 67,
    'trong': 36,
    'gong': 48,
  };

  group('native engine', () {
    late SfizzEngine engine;
    setUp(() => engine = SfizzEngine.openOffline(sampleRate: rate));
    tearDown(() => engine.close());

    for (final MapEntry(key: id, value: note) in notes.entries) {
      test('$id loads every region and sounds', () async {
        final sfz = File('$melobi/$id.sfz');
        final regions = '<region>'.allMatches(sfz.readAsStringSync()).length;
        expect(await engine.load(0, sfz.path), regions);
        expect(engine.preloadedSamples(0), greaterThan(0));
        expect(engine.unknownOpcodes(0), isEmpty);

        expect(rms(engine.render(rate ~/ 10)), 0, reason: 'silent at rest');
        engine.noteOn(0, note, 100);
        final sound = engine.render(rate);
        expect(rms(sound), greaterThan(0.002));
        expect(sound.every((v) => v.abs() <= 1.0), isTrue);
        engine.allOff(0);
        engine.render(rate);
        expect(rms(engine.render(rate ~/ 10)), lessThan(1e-4));
      });
    }

    test('đàn bầu bends up an octave, as its .sfz says', () async {
      await engine.load(0, '$melobi/bau.sfz');
      engine.noteOn(0, 72, 110);
      final straight = pitch(engine.render(rate), 9600, 4800, 300, 1500);
      engine.allOff(0);
      engine.render(rate);
      engine.bend(0, 1);
      engine.noteOn(0, 72, 110);
      final bent = pitch(engine.render(rate), 9600, 4800, 300, 1500);
      expect(straight, closeTo(523.25, 12));
      expect(bent / straight, closeTo(2, 0.04));
    });

    test('gain, master and the limiter', () async {
      await engine.load(0, '$melobi/trung.sfz');
      engine.setGain(0, 0);
      engine.render(rate ~/ 2);
      engine.noteOn(0, 67, 120);
      expect(rms(engine.render(rate ~/ 2)), lessThan(1e-4));
      engine.setGain(0, 4);
      engine.setMaster(4);
      engine.render(rate ~/ 2);
      for (final n in [60, 64, 67, 72, 76]) {
        engine.noteOn(0, n, 127);
      }
      final loud = engine.render(rate);
      expect(loud.fold(0.0, (m, v) => max(m, v.abs())),
          inInclusiveRange(0.5, 0.97));
    });

    test('six instruments at once, reloading while playing', () async {
      final ids = notes.keys.toList();
      for (var i = 0; i < ids.length; i++) {
        await engine.load(i, '$melobi/${ids[i]}.sfz');
      }
      for (var i = 0; i < ids.length; i++) {
        engine.noteOn(i, notes[ids[i]]!, 100);
      }
      engine.render(4800);
      expect(engine.stats.activeVoices, greaterThanOrEqualTo(6));
      await engine.load(0, '$melobi/tranh.sfz');
      expect(rms(engine.render(4800)), greaterThan(0.002));
      expect(engine.stats.droppedEvents, 0);
    });

    test('a missing file is an error, not a crash', () {
      expect(engine.load(0, '/nowhere.sfz'), throwsA(isA<SfizzException>()));
    });
  }, skip: skip);
}
