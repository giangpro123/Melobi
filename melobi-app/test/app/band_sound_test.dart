import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/app/backend/backend_controller.dart';
import 'package:melobi/app/settings/settings_store.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/local_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../music/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pressing play with the real loops sends notes for the stage players',
      () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsStore.load();
    final sink = FakeSink();
    final clock = FakeScheduler();
    final local = LocalBackend(sink: sink, scheduler: clock);
    final c = BackendController(settings: settings, local: local);
    await c.start();
    c.setBandPlaying(true);
    clock.advance(6000); // two bars at 92 bpm is about 5.2 s
    final ons = sink.log.where((l) => l.startsWith('on ')).toList();
    expect(ons.where((l) => l.startsWith('on bau')), isNotEmpty, reason: '$ons');
    expect(ons.where((l) => l.startsWith('on tranh')), isNotEmpty);
    expect(ons.where((l) => l.startsWith('on gong')), isEmpty);
    await c.shutdown();
  });

  test('real-time clock: notes arrive within 3 s of pressing play', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsStore.load();
    final sink = FakeSink();
    final local = LocalBackend(sink: sink);
    final c = BackendController(settings: settings, local: local);
    await c.start();
    c.setBandPlaying(true);
    await Future<void>.delayed(const Duration(seconds: 3));
    final ons = sink.log.where((l) => l.startsWith('on ')).toList();
    expect(ons, isNotEmpty);
    await c.shutdown();
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('the stage strip shows the real loop of each pattern', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsStore.load();
    final local = LocalBackend(sink: FakeSink(), scheduler: FakeScheduler());
    final c = BackendController(settings: settings, local: local);
    await c.start();
    String strip(List<bool> p) => p.map((on) => on ? 'x' : '.').join();
    expect(strip(c.patternOf(InstrumentId.bau, LoopSource.a)),
        'x.......x.....x.x.....x.x.......');
    expect(strip(c.patternOf(InstrumentId.gong, LoopSource.b)),
        'x.....x.....x...x.....x.....x...');
    expect(c.patternOf(InstrumentId.bau, LoopSource.mine), everyElement(false));
    await c.shutdown();
  });
}
