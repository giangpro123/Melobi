// The browser's sound against sfizz's, rendered offline in Chrome:
//   flutter test --platform chrome test/web
@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/audio/web/sfz.dart';
import 'package:melobi/core/audio/web/web_voice_sink.dart';
import 'package:melobi/core/backend.dart';
import 'package:web/web.dart' as web;

import 'sfizz_reference.dart';
import 'sound_cases.dart';

/// Browser tests can only fetch files under test/; test/app_assets links to
/// the app's assets.
class _Served extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final r = await web.window.fetch('/app_$key'.toJS).toDart;
    if (!r.ok) throw StateError('$key: ${r.status}');
    return ByteData.view((await r.arrayBuffer().toDart).toDart);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const slot = soundRate * 2; // 1.5 s measured, then half a second to fade
  final results = <String, List<double>>{};

  /// What is played in each two-second slot.
  final slots = <String, void Function(WebVoiceSink)>{
    for (final (id, midi, vel) in soundCases)
      '${id.name} $midi $vel': (s) => s.noteOn(id, midi, vel),
    'stopped': (s) {
      s.noteOn(InstrumentId.gong, 48, 120);
      s.allNotesOff(InstrumentId.gong);
    },
    'half breath': (s) {
      s.expression(InstrumentId.sao, 0.5);
      s.noteOn(InstrumentId.sao, 76, 60);
    },
    'muted': (s) {
      s.setVolume(InstrumentId.trung, 0);
      s.noteOn(InstrumentId.trung, 67, 120);
    },
  };

  setUpAll(() async {
    final ctx = web.OfflineAudioContext(
      2.toJS,
      slot * (slots.length + 1),
      soundRate,
    );
    final sink = WebVoiceSink(bundle: _Served(), context: ctx);
    await sink.load();
    await sink.allLoaded;
    var i = 1; // the first slot stays silent while the levels settle
    for (final play in slots.values) {
      final at = i++ * slot / soundRate;
      ctx.suspend(at).toDart.then((_) {
        play(sink);
        ctx.resume();
      });
      ctx.suspend(at + 1.6).toDart.then((_) {
        InstrumentId.values.forEach(sink.allNotesOff);
        ctx.resume();
      });
    }
    final out = await ctx.startRendering().toDart;
    final left = out.getChannelData(0).toDart;
    final right = out.getChannelData(1).toDart;
    i = 1;
    for (final name in slots.keys) {
      final from = i++ * slot;
      results[name] = measure(
        Float32List.sublistView(left, from, from + slot),
        Float32List.sublistView(right, from, from + slot),
      );
    }
    // ignore: avoid_print
    print(
      [
        for (final e in results.entries)
          '${e.key}: ${e.value.map((x) => x.toStringAsFixed(1)).toList()}'
              '  sfizz ${sfizzReference[e.key] ?? '-'}',
      ].join('\n'),
    );
  });

  test('every opcode in the instruments is supported', () async {
    for (final id in InstrumentId.values) {
      final text = await _Served().loadString(
        'assets/instruments/${id.name}.sfz',
      );
      expect(SfzInstrument.unsupported(text), isEmpty, reason: id.name);
      expect(SfzInstrument.parse(text).regions, isNotEmpty);
    }
  });

  for (final (id, midi, vel) in soundCases) {
    final name = '${id.name} $midi $vel';
    test('$name sounds like sfizz', () {
      final got = results[name]!, want = sfizzReference[name]!;
      const what = ['attack', 'body', 'tail', 'brightness'];
      for (var i = 0; i < 4; i++) {
        if (want[i] < -65 && got[i] < -65) continue; // silent in both
        expect(got[i], closeTo(want[i], 1.2), reason: what[i]);
      }
    });
  }

  test('volume 0 and all-notes-off are silent', () {
    expect(results['muted']![1], lessThan(-65));
    expect(results['stopped']![1], lessThan(-65));
  });

  test('half the breath is half the level (-6 dB)', () {
    expect(
      results['half breath']![1],
      closeTo(results['sao 76 60']![1] - 6, 0.5),
    );
  });
}
