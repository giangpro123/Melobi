import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/max/max.dart';

/// Plays the part of Max: a socket on 127.0.0.1 that records what the app
/// sends to "port 7400" and can send beacons and feedback back.
class FakeMax {
  FakeMax._(this.transport);
  final UdpOscTransport transport;
  final received = <OscDatagram>[];
  final raw = <Uint8List>[];
  final _waiters = <Completer<void>>[];

  static Future<FakeMax> start() async {
    final t = UdpOscTransport(
        listenPort: 0, bindAddress: InternetAddress.loopbackIPv4);
    await t.bind();
    final f = FakeMax._(t);
    t.datagrams.listen((d) {
      f.received.add(d);
      f.raw.add(d.data);
      for (final w in f._waiters.toList()) {
        if (!w.isCompleted) w.complete();
      }
    });
    return f;
  }

  int get port => transport.port;

  List<OscMessage> get messages =>
      [for (final d in received) ...decodeOscPacket(d.data)];

  void sendTo(int appPort, OscMessage m) =>
      transport.send(m.encode(), InternetAddress.loopbackIPv4, appPort);

  Future<void> until(bool Function() test) async {
    final end = DateTime.now().add(const Duration(seconds: 3));
    while (!test()) {
      if (DateTime.now().isAfter(end)) fail('timed out; got $messages');
      final c = Completer<void>();
      _waiters.add(c);
      await Future.any([c.future, Future.delayed(const Duration(milliseconds: 50))]);
    }
  }

  Future<void> close() => transport.close();
}

Future<(FakeMax, MaxBackend)> setUpPair({
  String? manual = '127.0.0.1',
  Duration beacon = const Duration(seconds: 1),
  int missed = 3,
}) async {
  final max = await FakeMax.start();
  final app = MaxBackend(
    transport: UdpOscTransport(
        listenPort: 0, bindAddress: InternetAddress.loopbackIPv4),
    hostPort: max.port,
    beaconInterval: beacon,
    missedBeacons: missed,
    manualHost: manual,
  );
  await app.start();
  return (max, app);
}

void main() {
  late FakeMax max;
  late MaxBackend app;

  Future<void> pair({String? manual = '127.0.0.1'}) async {
    (max, app) = await setUpPair(manual: manual);
    // A manual host sends hello at start; ignore it for the command tests.
    if (manual != null) {
      await max.until((() => max.messages.isNotEmpty));
      max.received.clear();
    }
  }

  tearDown(() async {
    await app.dispose();
    await max.close();
  });

  Future<List<OscMessage>> after(void Function() act, {int n = 1}) async {
    max.received.clear();
    act();
    await max.until(() => max.messages.length >= n);
    return max.messages;
  }

  test('manual host: hello carries our ip as a string, exact bytes', () async {
    (max, app) = await setUpPair();
    await max.until(() => max.raw.isNotEmpty);
    expect(max.raw.first, helloBytes('127.0.0.1'));
    final m = max.messages.first;
    expect(m.address, '/band/hello');
    expect(m.args, ['127.0.0.1']);
  });

  group('commands map to the addresses nc.app / nc.appband route', () {
    setUp(() => pair());

    test('touch: x y finger state, state 1 down / 2 move / 0 up', () async {
      var m = await after(() => app.touch(InstrumentId.tranh,
          const TouchPoint(2, TouchPhase.down, 0.25, 0.5)));
      expect(m.single.address, '/tranh/touch');
      expect(m.single.args, [0.25, 0.5, 2, 1]);
      m = await after(() => app.touch(InstrumentId.sao,
          const TouchPoint(0, TouchPhase.move, 0.1, 0.2)));
      expect(m.single.args.last, 2);
      m = await after(() => app.touch(InstrumentId.gong,
          const TouchPoint(0, TouchPhase.up, 0.1, 0.2)));
      expect(m.single.address, '/gong/touch');
      expect(m.single.args.last, 0);
    });

    test('touch clamps x, y to 0..1 and finger to 0..4', () async {
      final m = await after(() => app.touch(InstrumentId.bau,
          const TouchPoint(9, TouchPhase.down, 1.5, -2)));
      expect(m.single.args, [1.0, 0.0, 4, 1]);
    });

    test('rod goes to /bau/rod', () async {
      final m = await after(
          () => app.rod(const TouchPoint(0, TouchPhase.move, 0.5, 0.75)));
      expect(m.single.address, '/bau/rod');
      expect(m.single.args, [0.5, 0.75, 0, 2]);
    });

    test('per instrument controls', () async {
      for (final id in InstrumentId.values) {
        var m = await after(() => app.setBandOn(id, true));
        expect(m.single, OscMessage('/${id.name}/on', [1]));
        m = await after(() => app.setSource(id, LoopSource.mine));
        expect(m.single, OscMessage('/${id.name}/src', [2]));
        m = await after(() => app.setRecord(id, false));
        expect(m.single, OscMessage('/${id.name}/rec', [0]));
        m = await after(() => app.clearLoop(id));
        expect(m.single, OscMessage('/${id.name}/clear', [1]));
        m = await after(() => app.setVolume(id, 300));
        expect(m.single, OscMessage('/${id.name}/vol', [127]));
      }
    });

    test('band controls', () async {
      Future<void> check(void Function() act, String addr, List<Object> args) async {
        final m = await after(act);
        expect(m.single, OscMessage(addr, args));
      }

      await check(() => app.setPlaying(true), '/band/play', [1]);
      await check(() => app.setTempo(100), '/band/tempo', [40]); // slider + 60
      await check(() => app.setTempo(20), '/band/tempo', [0]);
      await check(() => app.setTempo(500), '/band/tempo', [80]);
      await check(() => app.setKey(4), '/band/key', [4]);
      await check(() => app.setKey(11), '/band/key', [6]);
      await check(() => app.setScale(ScaleId.unlocked), '/band/scale', [3]);
      await check(() => app.setReverb(20), '/band/reverb', [20]);
      await check(() => app.setMaster(100), '/band/volume', [100]);
      await check(() => app.setMetronome(false), '/band/metro', [0]);
    });
  });

  group('feedback', () {
    setUp(() => pair());

    Future<List<BackendEvent>> collect(void Function() send, int n) async {
      final got = <BackendEvent>[];
      final done = Completer<void>();
      final sub = app.events.listen((e) {
        got.add(e);
        if (got.length >= n && !done.isCompleted) done.complete();
      });
      send();
      await done.future.timeout(const Duration(seconds: 3));
      await sub.cancel();
      return got;
    }

    test('step, note, recstate, count', () async {
      final p = app.localPort;
      final got = await collect(() {
        max.sendTo(p, const OscMessage('/band/step', [17]));
        max.sendTo(p, const OscMessage('/trung/note', [5, 96]));
        max.sendTo(p, const OscMessage('/sao/recstate', [2]));
        max.sendTo(p, const OscMessage('/gong/count', [3]));
      }, 4);
      expect((got[0] as StepEvent).step, 17);
      final n = got[1] as NoteEvent;
      expect((n.instrument, n.step, n.velocity), (InstrumentId.trung, 5, 96));
      final r = got[2] as RecStateEvent;
      expect((r.instrument, r.state), (InstrumentId.sao, 2));
      final c = got[3] as CountEvent;
      expect((c.instrument, c.count), (InstrumentId.gong, 3));
    });

    test('float args and unknown addresses are tolerated', () async {
      final p = app.localPort;
      final got = await collect(() {
        max.sendTo(p, const OscMessage('/nope/x', [1]));
        max.sendTo(p, const OscMessage('/band/step', [3.0]));
      }, 1);
      expect((got.single as StepEvent).step, 3);
    });

    test('decodeBackendEvent', () {
      expect(MaxBackend.decodeBackendEvent(const OscMessage('/band/hello', [1])),
          isNull);
      expect(MaxBackend.decodeBackendEvent(const OscMessage('/bau/note', [1])),
          isNull);
    });
  });

  group('connection', () {
    test('manual host: searching, connected on any reply, lost after missed beacons',
        () async {
      (max, app) = await setUpPair(
          beacon: const Duration(milliseconds: 60), missed: 3);
      expect(app.connection, MaxConnection.searching);
      final states = <MaxConnection>[];
      app.connectionChanges.listen(states.add);
      max.sendTo(app.localPort, const OscMessage('/band/hello', [1]));
      await Future.delayed(const Duration(milliseconds: 30));
      expect(app.connection, MaxConnection.connected);
      // Beacon at the real cadence keeps it alive.
      for (var i = 0; i < 4; i++) {
        await Future.delayed(const Duration(milliseconds: 60));
        max.sendTo(app.localPort, const OscMessage('/band/hello', [1]));
      }
      expect(app.connection, MaxConnection.connected);
      await Future.delayed(const Duration(milliseconds: 400));
      expect(app.connection, MaxConnection.lost);
      expect(states, [MaxConnection.connected, MaxConnection.lost]);
      // While lost it keeps saying hello so Max points back at us.
      max.received.clear();
      await max.until(() => max.messages.any((m) => m.address == '/band/hello'));
      // And recovers when Max talks again.
      max.sendTo(app.localPort, const OscMessage('/band/hello', [1]));
      await Future.delayed(const Duration(milliseconds: 30));
      expect(app.connection, MaxConnection.connected);
    });

    test('discovery: first beacon sets the host and triggers a hello', () async {
      (max, app) = await setUpPair(manual: null);
      expect(app.host, isNull);
      // Commands before discovery are dropped, not queued.
      app.setPlaying(true);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(max.received, isEmpty);

      max.sendTo(app.localPort, const OscMessage('/band/hello', [1]));
      await max.until(() => max.messages.isNotEmpty);
      expect(app.host, InternetAddress.loopbackIPv4);
      expect(app.connection, MaxConnection.connected);
      expect(max.raw.first, helloBytes('127.0.0.1'));
    });

    test('before discovery, non-beacon traffic is ignored', () async {
      (max, app) = await setUpPair(manual: null);
      max.sendTo(app.localPort, const OscMessage('/band/step', [3]));
      await Future.delayed(const Duration(milliseconds: 80));
      expect(app.connection, MaxConnection.searching);
      expect(app.host, isNull);
    });

    test('setManualHost accepts an ip, rejects junk', () async {
      (max, app) = await setUpPair(manual: null);
      app.setManualHost('not an ip');
      expect(app.host, isNull);
      app.setManualHost(' 127.0.0.1 ');
      expect(app.host, InternetAddress.loopbackIPv4);
      await max.until(() => max.messages.isNotEmpty);
      app.setManualHost(null);
      expect(app.host, isNull);
    });
  });
}
