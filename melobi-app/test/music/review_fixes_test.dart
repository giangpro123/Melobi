import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/local_backend.dart';
import 'package:melobi/core/music/touch_maps.dart';

import 'fakes.dart';

/// One test per fix from the audio review.
void main() {
  late Rig rig;
  setUp(() async => rig = await Rig().started());

  void touch(InstrumentId id, TouchPhase ph, int x, int y, {int finger = 0}) =>
      rig.backend.touch(id,
          at(ph, px(x, surfaceWidth), px(y, surfaceHeight), finger: finger));

  test('a note is released at the pitch it started on, '
      'even after the free-scale switch', () {
    touch(InstrumentId.sao, TouchPhase.down, 100, 150);
    final on = rig.sink.where('on sao').single; // e.g. 'on sao 84 100'
    final started = on.split(' ')[2];
    rig.backend.setFreeScale(InstrumentId.sao, true);
    // Switching flushes the held note at its own pitch.
    expect(rig.sink.where('off sao'), ['off sao $started']);
    touch(InstrumentId.sao, TouchPhase.up, 100, 150);
    expect(rig.sink.where('off sao'), ['off sao $started'],
        reason: 'no second, wrong-pitch note-off');
  });

  test('after a key change a pending tap still releases its own note', () {
    touch(InstrumentId.bau, TouchPhase.down, 300, 150); // makenote, off in 50
    final started = rig.sink.where('on bau').single.split(' ')[2];
    rig.backend.setKey(4); // flushes held touch notes
    rig.clock.advance(60);
    expect(rig.sink.where('off bau'), everyElement('off bau $started'));
  });

  test('stopping play mid-recording stops the recording', () {
    rig.backend.setRecord(InstrumentId.bau, true);
    rig.clock.advance(rig.stepMs * 20); // count-in, then recording
    expect(rig.backend.engine.engine(InstrumentId.bau).recArm.state,
        isNot(0));
    rig.backend.setPlaying(false);
    expect(rig.backend.engine.engine(InstrumentId.bau).recArm.state, 0);
    expect(rig.events.whereType<RecStateEvent>().last.state, 0);
  });

  test('after a stall the clock carries on instead of replaying the gap', () {
    rig.backend.setPlaying(true);
    rig.clock.advance(rig.stepMs * 4);
    final before = rig.events.whereType<StepEvent>().length;
    rig.clock.stall(30000); // 30 s suspended: about 184 steps missed
    rig.clock.advance(rig.stepMs * 4);
    final burst = rig.events.whereType<StepEvent>().length - before;
    expect(burst, lessThanOrEqualTo(6));
  });

  test('sáo with two fingers: lifting the other finger keeps playing', () {
    touch(InstrumentId.sao, TouchPhase.down, 100, 150, finger: 0); // A
    touch(InstrumentId.sao, TouchPhase.down, 300, 150, finger: 1); // B
    rig.sink.log.clear();
    touch(InstrumentId.sao, TouchPhase.up, 300, 150, finger: 1); // B lifts
    // B's note stops and A's hole sounds again.
    expect(rig.sink.where('off sao'), hasLength(1));
    expect(rig.sink.where('on sao'), hasLength(1));
    rig.sink.log.clear();
    touch(InstrumentId.sao, TouchPhase.up, 100, 150, finger: 0); // A lifts
    expect(rig.sink.where('off sao'), hasLength(1));
    expect(rig.sink.where('on sao'), isEmpty);
  });

  test('sáo: lifting a finger that is not sounding changes nothing', () {
    touch(InstrumentId.sao, TouchPhase.down, 100, 150, finger: 0); // A
    touch(InstrumentId.sao, TouchPhase.down, 300, 150, finger: 1); // B sounds
    rig.sink.log.clear();
    touch(InstrumentId.sao, TouchPhase.up, 100, 150, finger: 0); // A lifts
    expect(rig.sink.log.where((l) => l.contains('sao')), isEmpty);
  });

  test('the band patterns load even when the sound fails to start', () async {
    final failing = _FailingSink();
    final b = LocalBackend(
        sink: failing, scheduler: FakeScheduler(), loopLoader: fakeLoops);
    await expectLater(b.start(), throwsA(isA<StateError>()));
    final table = b.engine.engine(InstrumentId.bau).looper.table;
    expect(table.lookup(0), isNotEmpty);
  });

  test('background stops the band and the audio device; front restarts it',
      () {
    rig.backend.setPlaying(true);
    rig.backend.suspendAudio();
    expect(rig.backend.engine.clock.running, isFalse);
    expect(rig.sink.log.last, 'suspend');
    rig.backend.resumeAudio();
    expect(rig.sink.log.last, 'resume');
  });
}

class _FailingSink extends FakeSink {
  @override
  Future<void> load() async => throw StateError('no audio device');
}
