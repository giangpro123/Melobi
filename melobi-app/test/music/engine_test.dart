import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/music/touch_maps.dart';

import 'fakes.dart';

void main() {
  late Rig rig;
  setUp(() async => rig = await Rig().started());

  Iterable<T> ev<T extends BackendEvent>() => rig.events.whereType<T>();
  const bau = InstrumentId.bau;

  test('start loads the sink and applies the loadmess levels', () {
    expect(rig.sink.loads, 1);
    expect(rig.sink.volume.length, 6);
    expect(rig.sink.volume.values.every((v) => v == 100), isTrue);
    expect(rig.sink.master, 100);
    expect(rig.sink.reverb, 20);
  });

  test('nothing ticks until play; play emits steps 0.. at 92 bpm', () {
    rig.clock.advance(5000);
    expect(ev<StepEvent>(), isEmpty);
    rig.backend.setPlaying(true);
    rig.clock.advance(rig.stepMs * 2.5);
    expect(ev<StepEvent>().map((e) => e.step), [0, 1, 2]);
    rig.backend.setPlaying(false);
    rig.clock.advance(5000);
    expect(ev<StepEvent>().length, 3);
  });

  test('band: loop notes play on their step with makenote length', () {
    rig.backend.setBandOn(bau, true); // also starts play
    // fake loops: tick 0 -> step 2 vel 108; tick 4 -> steps 4 and 5
    expect(rig.sink.log, ['on bau 65 108']); // bac base 60, step 2 -> 5
    rig.clock.advance(599);
    expect(rig.sink.where('off'), isEmpty);
    rig.clock.advance(1);
    expect(rig.sink.where('off'), ['off bau 65']);
    rig.clock.advance(rig.stepMs * 4 - 600 + 1);
    expect(rig.sink.where('on bau').sublist(1), [
      'on bau 69 94', // step 4 -> 4 -> 9
      'on bau 72 90', // step 5 -> octave up
    ]);
    expect(ev<NoteEvent>().map((e) => e.step), [2, 4, 5]);
  });

  test('band off stops the loop and releases pending band notes', () {
    rig.backend.setBandOn(bau, true);
    rig.backend.setBandOn(bau, false);
    expect(rig.sink.log, ['on bau 65 108', 'off bau 65']);
    rig.clock.advance(5000);
    expect(rig.sink.where('on').length, 1);
  });

  test('source switches the pattern block (src * 32)', () {
    rig.backend.setSource(bau, LoopSource.b);
    rig.backend.setBandOn(bau, true); // tick 0 plays index 32: step 1 vel 100
    expect(rig.sink.log.first, 'on bau 62 100');
    // Took effect on the next step, not mid-step.
  });

  test('turning an instrument on starts play but does not stop it when off',
      () {
    rig.backend.setBandOn(InstrumentId.sao, true);
    expect(rig.backend.engine.clock.running, isTrue);
    rig.backend.setBandOn(InstrumentId.sao, false);
    expect(rig.backend.engine.clock.running, isTrue);
  });

  test('key and scale changes release held notes first, then retune', () {
    rig.backend.touch(InstrumentId.sao,
        at(TouchPhase.down, px(10, surfaceWidth), px(50, surfaceHeight)));
    rig.backend.setKey(1); // D
    expect(rig.sink.log.last, 'off sao 86');
    rig.backend.touch(InstrumentId.bau, at(TouchPhase.down, 0.0, 0.5));
    expect(rig.sink.where('on bau').single, 'on bau 62 105'); // key D
    rig.backend.setScale(ScaleId.nam);
    rig.backend.touch(
        bau, at(TouchPhase.down, px(140, bauWidth), 0.5)); // step 1 -> +3
    expect(rig.sink.where('on bau').last, 'on bau 65 105');
  });

  test('free scale bypasses the locked scale for that instrument only', () {
    rig.backend.setFreeScale(bau, true);
    rig.backend.touch(bau, at(TouchPhase.down, px(140, bauWidth), 0.5));
    rig.backend.touch(InstrumentId.sao,
        at(TouchPhase.down, px(100, surfaceWidth), px(50, surfaceHeight)));
    expect(rig.sink.where('on bau').single, 'on bau 61 105'); // step 1 chromatic
    expect(rig.sink.where('on sao').single, 'on sao 84 100'); // still bac
  });

  test('metronome clicks on quarter notes, accent on the bar', () {
    rig.backend.setMetronome(true);
    rig.backend.setPlaying(true);
    rig.clock.advance(rig.stepMs * 16.5);
    expect(rig.sink.where('click'), [
      'click true', 'click false', 'click false', 'click false', //
      'click true',
    ]);
    rig.backend.setMetronome(false);
    rig.clock.advance(rig.stepMs * 8);
    expect(rig.sink.where('click').length, 5);
  });

  test('tempo change speeds up the steps', () {
    rig.backend.setTempo(120); // 125 ms
    rig.backend.setPlaying(true);
    rig.clock.advance(250);
    expect(ev<StepEvent>().length, 3);
  });

  test('volume, master and reverb pass straight to the sink', () {
    rig.backend.setVolume(InstrumentId.gong, 64);
    rig.backend.setMaster(80);
    rig.backend.setReverb(33);
    expect(rig.sink.volume[InstrumentId.gong], 64);
    expect(rig.sink.master, 80);
    expect(rig.sink.reverb, 33);
  });

  group('record', () {
    List<(int, int)> recstates() =>
        ev<RecStateEvent>().map((e) => (e.state, 0)).toList();

    test('arm, 4-3-2-1 count-in, two bars, then Mine', () {
      rig.backend.setRecord(bau, true);
      // Rec also selects Mine, switches the instrument on and starts play.
      expect(rig.backend.engine.engine(bau).looper.source, 2);
      expect(rig.backend.engine.engine(bau).looper.isOn, isTrue);
      expect(rig.backend.engine.clock.running, isTrue);
      expect(ev<RecStateEvent>().map((e) => e.state), [1, 2]);
      expect(ev<CountEvent>().map((e) => e.count), [4]);

      rig.clock.advance(rig.stepMs * 12 + 1); // through step 12
      expect(ev<CountEvent>().map((e) => e.count), [4, 3, 2, 1]);
      expect(rig.sink.where('click'),
          ['click true', 'click false', 'click false', 'click false']);

      rig.clock.advance(rig.stepMs * 4); // step 16: recording starts
      expect(ev<CountEvent>().last.count, 0);
      expect(ev<RecStateEvent>().last.state, 3);
      expect(rig.backend.engine.engine(bau).looper.isRecording, isTrue);

      rig.clock.advance(rig.stepMs * 16); // step 32: second bar
      expect(ev<RecStateEvent>().last.state, 4);
      rig.clock.advance(rig.stepMs * 16); // step 48: done
      expect(ev<RecStateEvent>().last.state, 0);
      expect(ev<CountEvent>().last.count, -1);
      expect(rig.backend.engine.engine(bau).looper.isRecording, isFalse);
      expect(recstates().map((e) => e.$1), [1, 2, 3, 4, 0]);
    });

    test('notes played while recording land at 64 + quantised step', () {
      rig.backend.setRecord(bau, true);
      rig.clock.advance(rig.stepMs * 16 + 1); // recording since step 16
      // Tick 20 plus 20% of a step: stays on step 20.
      rig.clock.advance(rig.stepMs * 4 - 1 + rig.stepMs * 0.2);
      rig.backend.touch(bau, at(TouchPhase.down, px(140, bauWidth), 0.5));
      // Tick 25 plus 80% of a step: rounds to 26.
      rig.clock.advance(rig.stepMs * 5 + rig.stepMs * 0.8 - rig.stepMs * 0.2);
      rig.backend.touch(bau, at(TouchPhase.down, px(200, bauWidth), 0.5));
      rig.clock.advance(200);
      final t = rig.backend.engine.engine(bau).looper.table;
      expect(t.lookup(84), [(step: 1, velocity: 105)]);
      expect(t.lookup(90), [(step: 2, velocity: 105)]);
      expect(t.lookup(89), isEmpty);
    });

    test('the recorded loop then plays back as source Mine', () {
      rig.backend.setRecord(bau, true);
      rig.clock.advance(rig.stepMs * 16 + 1);
      rig.clock.advance(rig.stepMs * 4 - 1 + rig.stepMs * 0.2); // step 20
      rig.backend.touch(bau, at(TouchPhase.down, px(140, bauWidth), 0.5));
      rig.clock.advance(rig.stepMs * 32); // finishes at tick 48
      expect(ev<RecStateEvent>().last.state, 0);
      rig.sink.log.clear();
      // Now at tick 52.2; step 20 comes round again at tick 84.
      rig.clock.advance(rig.stepMs * 32);
      final plays = rig.sink.where('on bau');
      expect(plays, contains('on bau 62 105'));
    });

    test('a new recording clears the old Mine loop first', () {
      final looper = rig.backend.engine.engine(bau).looper;
      looper.table.merge(70, 3, 99);
      rig.backend.setRecord(bau, true);
      rig.clock.advance(rig.stepMs * 16 + 1);
      expect(looper.table.lookup(70), isEmpty);
    });

    test('Clear removes only the Mine loop', () {
      final looper = rig.backend.engine.engine(bau).looper;
      looper.table.merge(70, 3, 99);
      rig.backend.clearLoop(bau);
      expect(looper.table.lookup(70), isEmpty);
      expect(looper.table.lookup(0), isNotEmpty);
    });

    test('Rec off cancels and stops recording', () {
      rig.backend.setRecord(bau, true);
      rig.clock.advance(rig.stepMs * 17);
      expect(rig.backend.engine.engine(bau).looper.isRecording, isTrue);
      rig.backend.setRecord(bau, false);
      expect(rig.backend.engine.engine(bau).looper.isRecording, isFalse);
      expect(ev<RecStateEvent>().last.state, 0);
    });

    test('pressing Rec mid-bar waits for the next bar line', () {
      rig.backend.setPlaying(true);
      rig.clock.advance(rig.stepMs * 5.5);
      rig.backend.setRecord(bau, true);
      expect(ev<CountEvent>(), isEmpty);
      rig.clock.advance(rig.stepMs * 10.6); // step 16
      expect(ev<CountEvent>().map((e) => e.count), [4]);
    });
  });

  test('dispose closes the stream and the sink', () async {
    await rig.backend.dispose();
    expect(rig.sink.log.last, 'dispose');
  });
}
