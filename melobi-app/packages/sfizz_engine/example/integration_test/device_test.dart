// Runs inside a real Android or iOS app. Makes no audible sound by default:
// notes are rendered to memory, and the speaker test opens the output but
// sends no notes.
//
// On a device whose audio is switched off (an emulator started with
// -no-audio), add --dart-define=LIVE_NOTES=true to also play live notes.
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sfizz_engine/sfizz_engine.dart';
import 'package:sfizz_engine_example/instruments.dart';

const liveNotes = bool.fromEnvironment('LIVE_NOTES');

double level(Float32List s) =>
    sqrt(s.fold(0.0, (sum, v) => sum + v * v) / s.length);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('all six instruments render to memory', (tester) async {
    final path = await unpackInstruments();
    final engine = SfizzEngine.openOffline();
    addTearDown(engine.close);
    for (final (slot, (id, _, note)) in instruments.indexed) {
      final watch = Stopwatch()..start();
      final regions = await engine.load(slot, '$path/$id.sfz');
      final loadMs = watch.elapsedMilliseconds;
      expect(engine.unknownOpcodes(slot), isEmpty);
      engine.noteOn(slot, note, 100);
      watch.reset();
      final sound = level(engine.render(48000));
      // ignore: avoid_print
      print('PROOF $id regions=$regions load=${loadMs}ms '
          'level=${sound.toStringAsFixed(5)} '
          'render1s=${watch.elapsedMilliseconds}ms');
      expect(sound, greaterThan(0.001));
      engine.allOff(slot);
      engine.render(4800);
    }
  });

  testWidgets('the audio output opens and runs', (tester) async {
    final path = await unpackInstruments();
    final engine = SfizzEngine.open();
    addTearDown(engine.close);
    for (final (slot, (id, _, _)) in instruments.indexed) {
      await engine.load(slot, '$path/$id.sfz');
    }
    engine.start();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    engine.stats;
    for (var i = 0; i < 40; i++) {
      if (liveNotes) {
        final (_, _, note) = instruments[i % 6];
        engine.noteOn(i % 6, note, 100);
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final stats = engine.stats;
    // ignore: avoid_print
    print('PROOF live notes=$liveNotes $stats');
    expect(stats.running, isTrue);
    expect(stats.sampleRate, greaterThanOrEqualTo(44100));
    expect(stats.framesRendered, greaterThan(stats.sampleRate));
    expect(stats.droppedEvents, 0);
    expect(stats.peak, liveNotes ? greaterThan(0.001) : 0.0);
  });
}
