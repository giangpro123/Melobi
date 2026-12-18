import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/music/touch_maps.dart';

import 'fakes.dart';

void main() {
  late Rig rig;
  setUp(() async => rig = await Rig().started());

  void down(InstrumentId id, double x, double y, {int finger = 0}) =>
      rig.backend.touch(id, at(TouchPhase.down, x, y, finger: finger));
  void move(InstrumentId id, double x, double y, {int finger = 0}) =>
      rig.backend.touch(id, at(TouchPhase.move, x, y, finger: finger));
  void up(InstrumentId id, double x, double y, {int finger = 0}) =>
      rig.backend.touch(id, at(TouchPhase.up, x, y, finger: finger));

  test('bau: tap plays the zone, off 50 ms later, notes publish an event', () {
    down(InstrumentId.bau, px(140, bauWidth), 0.5); // step 1: 60 + 2
    expect(rig.sink.log, ['on bau 62 105']);
    expect(rig.events.whereType<NoteEvent>().single.step, 1);
    rig.clock.advance(49);
    expect(rig.sink.log.length, 1);
    rig.clock.advance(1);
    expect(rig.sink.log.last, 'off bau 62');
    // Moving or lifting does not pluck again.
    move(InstrumentId.bau, px(300, bauWidth), 0.5);
    up(InstrumentId.bau, px(300, bauWidth), 0.5);
    expect(rig.sink.where('on').length, 1);
  });

  test('bau: pixel edges of the zones', () {
    down(InstrumentId.bau, px(133, bauWidth), 0.5);
    down(InstrumentId.bau, px(134, bauWidth), 0.5);
    down(InstrumentId.bau, px(450, bauWidth), 0.5);
    expect(rig.events.whereType<NoteEvent>().map((e) => e.step), [0, 1, 6]);
  });

  test('bau rod: drag up bends up, 90 px is the full 12 semitones', () {
    void rod(TouchPhase p, int y) =>
        rig.backend.rod(at(p, 0.5, (y + 0.5) / 304));
    rod(TouchPhase.down, 200);
    rod(TouchPhase.move, 200);
    rod(TouchPhase.move, 110); // 90 up
    rod(TouchPhase.move, 155); // 45 up
    rod(TouchPhase.move, 300); // far down, clipped
    rod(TouchPhase.up, 300);
    rod(TouchPhase.move, 10); // ignored: finger is up
    expect(rig.sink.where('bend'), [
      'bend bau 0.00',
      'bend bau 12.00',
      'bend bau 6.00',
      'bend bau -12.00',
      'bend bau 0.00',
    ]);
  });

  test('tranh: swipe plays each string once, a gap does not retrigger', () {
    double y(int pixel) => px(pixel, surfaceHeight);
    down(InstrumentId.tranh, 0.5, y(50)); // step 0
    move(InstrumentId.tranh, 0.5, y(55)); // same string
    move(InstrumentId.tranh, 0.5, y(60)); // step 1
    move(InstrumentId.tranh, 0.5, y(280)); // beyond the strings
    move(InstrumentId.tranh, 0.5, y(60)); // still step 1
    move(InstrumentId.tranh, 0.5, y(75)); // step 2
    expect(rig.events.whereType<NoteEvent>().map((e) => e.step), [0, 1, 2]);
    up(InstrumentId.tranh, 0.5, y(75));
    down(InstrumentId.tranh, 0.5, y(75)); // lifted, so step 2 plays again
    expect(rig.events.whereType<NoteEvent>().length, 4);
  });

  test('tranh: faster swipes are louder (5 ms -> 125, 300 ms -> 60, else 95)',
      () {
    double y(int pixel) => px(pixel, surfaceHeight);
    down(InstrumentId.tranh, 0.5, y(50));
    expect(rig.events.whereType<NoteEvent>().last.velocity, 95); // first
    rig.clock.advance(5);
    move(InstrumentId.tranh, 0.5, y(60));
    expect(rig.events.whereType<NoteEvent>().last.velocity, 125);
    rig.clock.advance(300);
    move(InstrumentId.tranh, 0.5, y(75));
    expect(rig.events.whereType<NoteEvent>().last.velocity, 60);
    rig.clock.advance(301);
    move(InstrumentId.tranh, 0.5, y(90));
    expect(rig.events.whereType<NoteEvent>().last.velocity, 95);
    rig.clock.advance(152.5); // halfway between 5 and 300
    move(InstrumentId.tranh, 0.5, y(100));
    expect(rig.events.whereType<NoteEvent>().last.velocity, 92);
  });

  test('tranh: two fingers dedupe independently', () {
    double y(int pixel) => px(pixel, surfaceHeight);
    down(InstrumentId.tranh, 0.5, y(50), finger: 0);
    down(InstrumentId.tranh, 0.5, y(50), finger: 1);
    expect(rig.events.whereType<NoteEvent>().length, 2);
  });

  test('sao: hold blows, sliding changes hole mono, release stops', () {
    // y=50 px is full breath.
    down(InstrumentId.sao, px(10, surfaceWidth), px(50, surfaceHeight));
    expect(rig.sink.log, ['expr sao 1.00', 'on sao ${72 + 14} 100']);
    // step 6 -> 6 div 5 = octave 1 + table[1]=2 -> 72+12+2 = 86
    move(InstrumentId.sao, px(100, surfaceWidth), px(260, surfaceHeight));
    expect(rig.sink.log.sublist(2),
        ['expr sao 0.15', 'off sao 86', 'on sao 84 100']);
    // Same hole: no retrigger, breath still follows y.
    move(InstrumentId.sao, px(110, surfaceWidth), px(155, surfaceHeight));
    expect(rig.sink.where('on').length, 2);
    expect(rig.sink.log.last, 'expr sao 0.57');
    up(InstrumentId.sao, 0.5, 0.5);
    expect(rig.sink.log.last, 'off sao 84');
  });

  test('trung: tube from y, louder in the middle of the bar', () {
    down(InstrumentId.trung, px(220, surfaceWidth), px(30, surfaceHeight));
    down(InstrumentId.trung, px(539, surfaceWidth), px(100, surfaceHeight),
        finger: 1);
    final notes = rig.events.whereType<NoteEvent>().toList();
    expect([notes[0].step, notes[0].velocity], [1, 120]);
    expect([notes[1].step, notes[1].velocity], [3, 60]);
    expect(rig.sink.where('on trung').first, 'on trung 62 120'); // bac step 1
    rig.clock.advance(50);
    expect(rig.sink.where('off trung').length, 2);
  });

  test('trong: centre is deep, edge is bright, notes are step + 36', () {
    // columns by x: 0..122 0, 123..267 1, 268..411 2, 412.. 3; centre y 110..204
    down(InstrumentId.trong, px(50, surfaceWidth), px(150, surfaceHeight));
    down(InstrumentId.trong, px(50, surfaceWidth), px(20, surfaceHeight));
    down(InstrumentId.trong, px(500, surfaceWidth), px(150, surfaceHeight));
    expect(rig.events.whereType<NoteEvent>().map((e) => e.step), [0, 1, 2]);
    expect(rig.sink.where('on'), [
      'on trong 36 105',
      'on trong 37 105',
      'on trong 38 105',
    ]);
    // Drums ignore the key and scale.
    rig.backend.setKey(3);
    rig.backend.setScale(ScaleId.nam);
    down(InstrumentId.trong, px(50, surfaceWidth), px(150, surfaceHeight));
    expect(rig.sink.where('on').last, 'on trong 36 105');
  });

  test('gong: every tap strikes and rings out; a second tap strikes again',
      () {
    final x = px(260, surfaceWidth);
    final top = px(50, surfaceHeight); // gong 3 at x 240..302
    down(InstrumentId.gong, x, top);
    expect(rig.sink.log, ['on gong 43 110']); // step 3: 36 + table[3]=7
    rig.clock.advance(100);
    up(InstrumentId.gong, x, top);
    rig.clock.advance(5000);
    expect(rig.sink.where('off gong'), isEmpty, reason: 'a quick tap rings');
    // Struck again while ringing: off then on, and the ring starts over.
    down(InstrumentId.gong, x, top);
    up(InstrumentId.gong, x, top);
    expect(rig.sink.where('on gong').length, 2);
    expect(rig.sink.where('off gong').length, 1);
    rig.clock.advance(5999);
    expect(rig.sink.where('off gong').length, 1);
    rig.clock.advance(1);
    expect(rig.sink.where('off gong').length, 2);
  });

  test('gong: bottom row uses its own map, gaps are silent', () {
    down(InstrumentId.gong, px(100, surfaceWidth), px(50, surfaceHeight));
    down(InstrumentId.gong, px(170, surfaceWidth), px(200, surfaceHeight));
    down(InstrumentId.gong, px(310, surfaceWidth), px(200, surfaceHeight));
    expect(rig.events.whereType<NoteEvent>().map((e) => e.step), [2, 0]);
  });

  test('every NoteEvent is a scale step, every sink note a MIDI note', () {
    down(InstrumentId.tranh, 0.5, px(260 - 1, surfaceHeight));
    expect(rig.events.whereType<NoteEvent>().single.step, 15);
    // 15 div 5 = 3 octaves, +table[0]: 48 + 36 = 84
    expect(rig.sink.log.single, startsWith('on tranh 84'));
  });
}
