// Renders offline; nothing here makes a sound.
//
//   tool/prepare_instruments.py
//   (cd packages/sfizz_engine && tool/build_native.sh host)
//   SFIZZ_ENGINE_LIBRARY=$PWD/packages/sfizz_engine/build/native/host/libsfizz_engine.dylib flutter test
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/audio/click_sound.dart';
import 'package:melobi/core/audio/instrument_assets.dart';
import 'package:melobi/core/audio/sfizz_voice_sink.dart';
import 'package:melobi/core/backend.dart';
import 'package:sfizz_engine/sfizz_engine.dart';

const rate = 48000;
final assetDir = Directory('assets/instruments');

/// Serves `assets/instruments/...` straight from disk.
class DiskBundle extends CachingAssetBundle {
  DiskBundle({this.version});
  final String? version;

  @override
  Future<ByteData> load(String key) async {
    if (version != null && key.endsWith('version.txt')) {
      return ByteData.view(Uint8List.fromList(version!.codeUnits).buffer);
    }
    final bytes = File(key).readAsBytesSync();
    return ByteData.view(Uint8List.fromList(bytes).buffer);
  }
}

double rms(Float32List s) {
  var sum = 0.0;
  for (final v in s) {
    sum += v * v;
  }
  return sqrt(sum / s.length);
}

const notes = {
  InstrumentId.bau: 76,
  InstrumentId.tranh: 60,
  InstrumentId.sao: 76,
  InstrumentId.trung: 67,
  InstrumentId.trong: 36,
  InstrumentId.gong: 48,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final skipEngine = Platform.environment.containsKey('SFIZZ_ENGINE_LIBRARY')
      ? null
      : 'set SFIZZ_ENGINE_LIBRARY to a desktop build of sfizz_engine';
  final skipAssets = assetDir.existsSync()
      ? null
      : 'run tool/prepare_instruments.py first';

  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('melobi_audio_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('InstrumentAssets', () {
    test('copies once, skips when current, redoes when the version changes',
        () async {
      final target = Directory('${tmp.path}/out');
      var assets = InstrumentAssets(target: target, bundle: DiskBundle());
      final steps = <double>[];
      expect(await assets.extract(onProgress: steps.add), target.path);
      expect(steps.last, 1);
      final names = File('assets/instruments/files.txt')
          .readAsLinesSync()
          .where((n) => n.isNotEmpty);
      for (final n in names) {
        expect(File('${target.path}/$n').existsSync(), isTrue, reason: n);
      }

      // Same version: untouched, even a change we make by hand survives.
      final sfz = File('${target.path}/bau.sfz')..writeAsStringSync('mine');
      await assets.extract();
      expect(sfz.readAsStringSync(), 'mine');

      // New version: copied again.
      assets = InstrumentAssets(target: target, bundle: DiskBundle(version: 'v2'));
      await assets.extract();
      expect(sfz.readAsStringSync(), contains('<region>'));

      // A deleted file is noticed even at the same version.
      sfz.deleteSync();
      await assets.extract();
      expect(sfz.existsSync(), isTrue);
    }, skip: skipAssets);
  });

  group('ClickSound', () {
    test('writes a valid WAV and an sfz with both notes', () async {
      final path = await ClickSound.write(Directory('${tmp.path}/click'));
      final sfz = File(path).readAsStringSync();
      expect(sfz, contains('key=${ClickSound.accentNote}'));
      expect(sfz, contains('key=${ClickSound.beatNote}'));
      final wav = File('${tmp.path}/click/click_beat.wav').readAsBytesSync();
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    });
  });

  test('a failed start can be retried (the failure is not cached)', () async {
    var opens = 0;
    final sink = SfizzVoiceSink(
      openEngine: () {
        opens++;
        throw SfizzException('no audio device');
      },
      storage: () async => Directory('${tmp.path}/instruments'),
      assets: (dir) => InstrumentAssets(target: dir, bundle: DiskBundle()),
    );
    await expectLater(sink.load(), throwsA(isA<SfizzException>()));
    await expectLater(sink.load(), throwsA(isA<SfizzException>()));
    expect(opens, 2);
    await sink.dispose();
  }, skip: skipAssets);

  group('SfizzVoiceSink', () {
    late SfizzVoiceSink sink;
    late SfizzEngine engine;

    setUp(() async {
      sink = SfizzVoiceSink(
        openEngine: () => SfizzEngine.openOffline(sampleRate: rate),
        storage: () async => Directory('${tmp.path}/instruments'),
        assets: (dir) => InstrumentAssets(target: dir, bundle: DiskBundle()),
      );
    });
    tearDown(() => sink.dispose());

    Future<void> loaded() async {
      final events = <LoadProgress>[];
      final sub = sink.progress.listen(events.add);
      await sink.load();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      engine = sink.engine!;
      expect(events.last.done, isTrue);
      expect(events.map((e) => e.fraction), isNotEmpty);
      expect(
          events.map((e) => e.fraction).toList(),
          orderedEquals(
              events.map((e) => e.fraction).toList()..sort()),
          reason: 'progress never goes backwards');
    }

    test('loads all six instruments from the extracted FLAC', () async {
      await loaded();
      for (final id in InstrumentId.values) {
        expect(engine.preloadedSamples(id.index), greaterThan(0), reason: id.name);
        expect(engine.unknownOpcodes(id.index), isEmpty, reason: id.name);
      }
      expect(rms(engine.render(rate ~/ 10)), 0, reason: 'silent at rest');
    }, skip: skipEngine ?? skipAssets);

    for (final MapEntry(key: id, value: note) in notes.entries) {
      test('${id.name} sounds, then stops on allNotesOff', () async {
        await loaded();
        sink.noteOn(id, note, 100);
        final sound = engine.render(rate);
        expect(rms(sound), greaterThan(0.002));
        expect(sound.every((v) => v.abs() <= 1.0), isTrue);
        sink.allNotesOff(id);
        engine.render(rate);
        expect(rms(engine.render(rate ~/ 10)), lessThan(1e-4));
      }, skip: skipEngine ?? skipAssets);
    }

    test('volume 0 mutes one instrument, master 0 mutes everything', () async {
      await loaded();
      sink.setVolume(InstrumentId.trung, 0);
      engine.render(rate ~/ 2);
      sink.noteOn(InstrumentId.trung, 67, 120);
      expect(rms(engine.render(rate ~/ 2)), lessThan(1e-4));
      sink.setVolume(InstrumentId.trung, 100);
      sink.noteOn(InstrumentId.trung, 64, 120);
      expect(rms(engine.render(rate ~/ 2)), greaterThan(0.002));

      sink.setMaster(0);
      engine.render(rate ~/ 2);
      expect(rms(engine.render(rate ~/ 4)), lessThan(1e-4));
    }, skip: skipEngine ?? skipAssets);

    test('volume follows the Max curve: 50 is a quarter of the gain', () async {
      await loaded();
      double level(int volume) {
        sink.allNotesOff(InstrumentId.trung);
        engine.render(rate);
        sink.setVolume(InstrumentId.trung, volume);
        engine.render(rate ~/ 2);
        sink.noteOn(InstrumentId.trung, 67, 100);
        final r = rms(engine.render(rate ~/ 4));
        return r;
      }

      final full = level(100);
      final half = level(50);
      expect(half / full, closeTo(0.25, 0.05));
    }, skip: skipEngine ?? skipAssets);

    test('bầu bend of 12 semitones doubles the pitch, 6 is a tritone', () async {
      await loaded();
      double ratio(double semitones) {
        engine.render(rate ~/ 2);
        sink.bend(InstrumentId.bau, 0);
        sink.noteOn(InstrumentId.bau, 72, 110);
        final straight = _pitch(engine.render(rate), 9600, 4800, 300, 1500);
        sink.allNotesOff(InstrumentId.bau);
        engine.render(rate);
        sink.bend(InstrumentId.bau, semitones);
        sink.noteOn(InstrumentId.bau, 72, 110);
        final bent = _pitch(engine.render(rate), 9600, 4800, 300, 1500);
        sink.allNotesOff(InstrumentId.bau);
        engine.render(rate);
        return bent / straight;
      }

      expect(ratio(12), closeTo(2, 0.05));
      expect(ratio(6), closeTo(pow(2, 0.5), 0.04));
    }, skip: skipEngine ?? skipAssets);

    test('the click sounds, louder on the accent', () async {
      await loaded();
      sink.click(accent: false);
      final beat = rms(engine.render(rate ~/ 10));
      engine.render(rate);
      sink.click(accent: true);
      final accent = rms(engine.render(rate ~/ 10));
      expect(beat, greaterThan(0.001));
      expect(accent, greaterThan(beat));
    }, skip: skipEngine ?? skipAssets);

    test('expression and reverb are accepted; reverb is only remembered',
        () async {
      await loaded();
      sink.expression(InstrumentId.sao, 0.5);
      sink.setReverb(60);
      expect(sink.reverb, 60);
      sink.noteOn(InstrumentId.sao, 76, 100);
      expect(rms(engine.render(rate ~/ 2)), greaterThan(0.001));
      expect(engine.stats.droppedEvents, 0);
    }, skip: skipEngine ?? skipAssets);

    test('sáo breath is a linear gain, as in Max (0.5 -> half level)',
        () async {
      await loaded();
      double level(double breath) {
        sink.allNotesOff(InstrumentId.sao);
        engine.render(rate);
        sink.expression(InstrumentId.sao, breath);
        sink.noteOn(InstrumentId.sao, 76, 100);
        return rms(engine.render(rate ~/ 2));
      }

      final full = level(1);
      expect(level(0.5) / full, closeTo(0.5, 0.06));
      expect(level(0.15) / full, closeTo(0.15, 0.03));
    }, skip: skipEngine ?? skipAssets);

    test('calls before load are ignored, load twice is one load', () async {
      sink.noteOn(InstrumentId.bau, 76, 100);
      sink.setVolume(InstrumentId.bau, 50);
      final a = sink.load();
      expect(identical(a, sink.load()), isTrue);
      await a;
    }, skip: skipEngine ?? skipAssets);
  });
}

/// Same autocorrelation pitch finder as the plugin's tests.
double _pitch(Float32List s, int from, int frames, double low, double high) {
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
  return rate / scores.entries.firstWhere((e) => e.value > best * 0.97).key;
}
