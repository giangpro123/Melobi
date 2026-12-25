import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/app/app.dart';
import 'package:melobi/app/backend/backend_controller.dart';
import 'package:melobi/app/settings/settings_store.dart';
import 'package:melobi/core/audio/instrument_assets.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/local_backend.dart';
import 'package:melobi/core/max/max.dart';
import 'package:melobi/core/music/looper.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../music/fakes.dart';

/// Records what the Max link would send; never touches the network.
class MemoryTransport implements OscTransport {
  final sent = <OscMessage>[];
  final _in = StreamController<OscDatagram>.broadcast();
  bool closed = false;

  @override
  Future<void> bind() async {}
  @override
  int get port => 7401;
  @override
  Stream<OscDatagram> get datagrams => _in.stream;
  @override
  void send(Uint8List data, InternetAddress to, int port) =>
      sent.add(OscMessage.decode(data));
  @override
  Future<void> close() async {
    closed = true;
    await _in.close();
  }

  List<Object> last(String address) =>
      sent.lastWhere((m) => m.address == address).args;
}

class Harness {
  Harness(this.settings) {
    local = LocalBackend(sink: sink, scheduler: clock, loopLoader: fakeLoops);
    controller = BackendController(
      settings: settings,
      local: local,
      progress: progress.stream,
      maxFactory: (host) {
        final t = MemoryTransport();
        transports.add(t);
        return MaxBackend(
          transport: t,
          manualHost: host,
          localAddress: (_) async => '10.0.0.2',
        );
      },
    );
  }

  final SettingsStore settings;
  final sink = FakeSink();
  final clock = FakeScheduler();
  final progress = StreamController<LoadProgress>.broadcast();
  final transports = <MemoryTransport>[];
  late final LocalBackend local;
  late final BackendController controller;

  static Future<Harness> create([Map<String, Object> prefs = const {}]) async {
    // Free play (the story already done) unless a test says otherwise.
    SharedPreferences.setMockInitialValues({'story.finished': true, ...prefs});
    return Harness(await SettingsStore.load());
  }

  /// Lets the Max switch (a chain of futures) finish.
  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  test('start pushes the Max defaults to the device engine', () async {
    final h = await Harness.create();
    await h.controller.start();
    expect(h.controller.ready, isTrue);
    expect(h.controller.backend, same(h.local));
    expect(h.local.engine.clock.bpm, 92);
    expect(h.sink.reverb, 20);
    expect(h.sink.master, 100);
    for (final id in InstrumentId.values) {
      expect(h.sink.volume[id], 100, reason: id.name);
    }
    await h.controller.shutdown();
  });

  test('settings changes reach the engine, unchanged ones are not resent',
      () async {
    final h = await Harness.create();
    await h.controller.start();
    final e = h.local.engine;

    await h.settings.setTempo(120);
    expect(e.clock.bpm, 120);
    await h.settings.setKey(4); // G
    expect(e.settings.root, 7);
    await h.settings.setScale(ScaleId.nam);
    expect(e.settings.scale, ScaleId.nam);
    await h.settings.setVolume(InstrumentId.sao, 40);
    expect(h.sink.volume[InstrumentId.sao], 40);
    await h.settings.setFreeScale(InstrumentId.bau, true);
    expect(e.engine(InstrumentId.bau).freeScale, isTrue);
    expect(e.engine(InstrumentId.sao).freeScale, isFalse);

    // A held note survives a settings change that does not touch key/scale.
    h.local.touch(InstrumentId.sao,
        TouchPoint(0, TouchPhase.down, px(100, 540), px(100, 304)));
    final offs = h.sink.where('off').length;
    await h.settings.setMaster(90);
    expect(h.sink.where('off').length, offs);
    await h.controller.shutdown();
  });

  test('band play turns on the loops of the players on stage only; '
      'joining while playing starts one; stop stops', () async {
    final h = await Harness.create();
    await h.controller.start();
    expect(h.controller.onStage, {InstrumentId.bau, InstrumentId.tranh});
    h.controller.setBandPlaying(true);
    expect(h.controller.playing, isTrue);
    expect(h.local.engine.clock.running, isTrue);
    for (final id in InstrumentId.values) {
      expect(h.local.engine.engine(id).looper.isOn,
          h.controller.onStage.contains(id), reason: id.name);
    }
    h.controller.setOnStage(InstrumentId.gong, true);
    expect(h.local.engine.engine(InstrumentId.gong).looper.isOn, isTrue);
    h.controller.setOnStage(InstrumentId.bau, false);
    expect(h.local.engine.engine(InstrumentId.bau).looper.isOn, isFalse);
    h.controller.setBandPlaying(false);
    expect(h.local.engine.clock.running, isFalse);
    await h.controller.shutdown();
  });

  test('a valid Max host swaps in MaxBackend, clearing it swaps back',
      () async {
    final h = await Harness.create({'tempo': 100});
    await h.controller.start();
    h.controller.setBandPlaying(true);

    await h.settings.setMaxHost('192.168.1'); // not an address: ignored
    await h.settle();
    expect(h.controller.max, isNull);

    await h.settings.setMaxHost('127.0.0.1');
    await h.settle();
    final max = h.controller.max!;
    expect(h.controller.backend, same(max));
    expect(h.local.engine.clock.running, isFalse, reason: 'device stops');
    final t = h.transports.single;
    expect(t.last('/band/hello'), ['10.0.0.2']);
    expect(t.last('/band/tempo'), [40]); // 100 BPM on the 0..80 slider
    expect(t.last('/band/reverb'), [20]);
    expect(t.last('/bau/vol'), [100]);

    await h.settings.setTempo(140);
    expect(t.last('/band/tempo'), [80]);

    await h.settings.setMaxHost('');
    await h.settle();
    expect(h.controller.max, isNull);
    expect(h.controller.backend, same(h.local));
    expect(t.closed, isTrue);
    expect(h.local.engine.clock.bpm, 140);
    await h.controller.shutdown();
  });

  test('cycleSource goes a, b, mine, a and skips mine without a recording',
      () async {
    final h = await Harness.create();
    await h.controller.start();
    final c = h.controller;
    final looper = h.local.engine.engine(InstrumentId.bau).looper;
    expect(c.sourceOf(InstrumentId.bau), LoopSource.a);
    c.cycleSource(InstrumentId.bau);
    expect(c.sourceOf(InstrumentId.bau), LoopSource.b);
    expect(looper.source, LoopSource.b.index);
    c.cycleSource(InstrumentId.bau); // nothing recorded: back to a
    expect(c.sourceOf(InstrumentId.bau), LoopSource.a);
    expect(looper.source, LoopSource.a.index);

    looper.table.merge(Looper.mineBase + 3, 5, 90);
    expect(h.local.hasRecording(InstrumentId.bau), isTrue);
    expect(h.local.hasRecording(InstrumentId.sao), isFalse);
    c.cycleSource(InstrumentId.bau);
    c.cycleSource(InstrumentId.bau);
    expect(c.sourceOf(InstrumentId.bau), LoopSource.mine);
    expect(looper.source, LoopSource.mine.index);
    c.cycleSource(InstrumentId.bau);
    expect(c.sourceOf(InstrumentId.bau), LoopSource.a);
    await h.controller.shutdown();
  });

  test('sources are sent again when the backend swaps', () async {
    final h = await Harness.create();
    await h.controller.start();
    h.controller.setSource(InstrumentId.sao, LoopSource.b);
    h.controller.setSource(InstrumentId.gong, LoopSource.b);

    await h.settings.setMaxHost('127.0.0.1');
    await h.settle();
    final t = h.transports.single;
    expect(t.last('/sao/src'), [LoopSource.b.index]);
    expect(t.last('/gong/src'), [LoopSource.b.index]);
    expect(t.last('/bau/src'), [LoopSource.a.index]);
    h.controller.cycleSource(InstrumentId.sao); // Max: no mine, back to a
    expect(h.controller.sourceOf(InstrumentId.sao), LoopSource.a);
    expect(t.last('/sao/src'), [LoopSource.a.index]);

    await h.settings.setMaxHost('');
    await h.settle();
    expect(h.local.engine.engine(InstrumentId.sao).looper.source, 0);
    expect(h.local.engine.engine(InstrumentId.gong).looper.source, 1);
    await h.controller.shutdown();
  });

  testWidgets('pattern seals sit under players on stage and cycle the source',
      (tester) async {
    final h = await Harness.create();
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await h.controller.start();
    await tester.pumpWidget(
        MelobiApp(settings: h.settings, backend: h.controller));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pattern-bau')), findsOneWidget);
    expect(find.byKey(const Key('pattern-tranh')), findsOneWidget);
    expect(find.byKey(const Key('pattern-sao')), findsNothing);
    expect(tester.getSize(find.byKey(const Key('pattern-bau'))).shortestSide,
        greaterThanOrEqualTo(48));

    await tester.tap(find.byKey(const Key('pattern-bau')));
    await tester.pumpAndSettle();
    expect(h.controller.sourceOf(InstrumentId.bau), LoopSource.b);
    expect(h.controller.sourceOf(InstrumentId.tranh), LoopSource.a);
    // The seal is not the player: still on the stage screen.
    expect(find.byKey(const Key('band-toggle')), findsOneWidget);

    h.controller.setOnStage(InstrumentId.sao, true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pattern-sao')), findsOneWidget);
    h.controller.setOnStage(InstrumentId.bau, false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pattern-bau')), findsNothing);

    await h.controller.shutdown();
    await h.progress.close();
  });

  testWidgets('splash until ready, then the stage drives the backend',
      (tester) async {
    final h = await Harness.create();
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
        MelobiApp(settings: h.settings, backend: h.controller));
    h.progress.add(const LoadProgress(LoadStage.extracting, 0.4));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('splash')), findsOneWidget);
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .value,
        0.4);

    await h.controller.start();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('splash')), findsNothing);

    await tester.tap(find.byKey(const Key('band-toggle')));
    await tester.pump();
    expect(h.local.engine.clock.running, isTrue);
    await tester.tap(find.byKey(const Key('band-toggle')));
    await tester.pump();
    expect(h.local.engine.clock.running, isFalse);

    // Free-scale switch on the instrument screen reaches the engine.
    await tester.tap(find.byKey(const Key('player-trung')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('free-scale')));
    await tester.pumpAndSettle();
    expect(h.local.engine.engine(InstrumentId.trung).freeScale, isTrue);

    await h.controller.shutdown();
    await h.progress.close();
  });

  testWidgets('global Unlocked scale shows the free-scale switch on, fixed',
      (tester) async {
    final h = await Harness.create({'scale': ScaleId.unlocked.index});
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await h.controller.start();
    await tester.pumpWidget(
        MelobiApp(settings: h.settings, backend: h.controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-bau')));
    await tester.pumpAndSettle();
    final sw = tester.widget<Switch>(find.byKey(const Key('free-scale')));
    expect(sw.value, isTrue);
    expect(sw.onChanged, isNull);
    await h.controller.shutdown();
    await h.progress.close();
  });

  test('going to the background stops the band and pauses the audio device',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final h = await Harness.create();
    await h.controller.start();
    h.controller.setBandPlaying(true);
    h.controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(h.controller.playing, isFalse);
    expect(h.local.engine.clock.running, isFalse);
    expect(h.sink.log, contains('suspend'));
    h.controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(h.sink.log.last, 'resume');
    expect(h.controller.playing, isFalse, reason: 'play waits for the child');
    await h.controller.shutdown();
  });
}
