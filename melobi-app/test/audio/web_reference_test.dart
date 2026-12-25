// Measures sfizz so that test/web/web_voice_sink_test.dart can compare the
// browser's sound with it. Rewrite the reference after changing an instrument:
//   MELOBI_UPDATE_REFERENCE=1 SFIZZ_ENGINE_LIBRARY=... \
//     flutter test test/audio/web_reference_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/audio/instrument_assets.dart';
import 'package:melobi/core/audio/sfizz_voice_sink.dart';
import 'package:sfizz_engine/sfizz_engine.dart';

import '../web/sfizz_reference.dart';
import '../web/sound_cases.dart';

class _Disk extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final skip = !Platform.environment.containsKey('SFIZZ_ENGINE_LIBRARY')
      ? 'set SFIZZ_ENGINE_LIBRARY'
      : !Directory('assets/instruments').existsSync()
      ? 'run tool/prepare_instruments.py first'
      : null;

  test('the sfizz reference for the web engine is up to date', () async {
    final tmp = Directory.systemTemp.createTempSync('melobi_ref_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final found = <String, List<double>>{};
    for (final (id, midi, vel) in soundCases) {
      late SfizzEngine engine;
      final sink = SfizzVoiceSink(
        openEngine: () =>
            engine = SfizzEngine.openOffline(sampleRate: soundRate),
        storage: () async => Directory('${tmp.path}/i'),
        assets: (d) => InstrumentAssets(target: d, bundle: _Disk()),
      );
      await sink.load();
      engine.render(soundRate ~/ 2);
      sink.noteOn(id, midi, vel);
      final s = engine.render(soundRate * 3 ~/ 2);
      final n = s.length ~/ 2;
      found['${id.name} $midi $vel'] = measure(
        Float32List.fromList([for (var i = 0; i < n; i++) s[2 * i]]),
        Float32List.fromList([for (var i = 0; i < n; i++) s[2 * i + 1]]),
      );
      await sink.dispose();
    }
    if (Platform.environment.containsKey('MELOBI_UPDATE_REFERENCE')) {
      final b = StringBuffer(
        '// Written by test/audio/web_reference_test.dart. dB, see measure().\n'
        'const sfizzReference = <String, List<double>>{\n',
      );
      found.forEach((k, v) {
        b.writeln("  '$k': [${v.map((x) => x.toStringAsFixed(1)).join(', ')}],");
      });
      File('test/web/sfizz_reference.dart').writeAsStringSync('$b};\n');
      return;
    }
    found.forEach((k, v) {
      for (var i = 0; i < v.length; i++) {
        expect(v[i], closeTo(sfizzReference[k]![i], 1), reason: '$k #$i');
      }
    });
  }, skip: skip);
}
