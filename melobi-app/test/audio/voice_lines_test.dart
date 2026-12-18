import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/core/audio/mascot_voice.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every line is bundled in both languages, with its real length',
      () async {
    final dir = await Directory.systemTemp.createTemp('voice');
    addTearDown(() => dir.delete(recursive: true));
    final sfz = await VoiceLines.write(dir);
    expect(sfz, isNotNull);
    final text = File(sfz!).readAsStringSync();
    for (final lang in VoiceLines.langs) {
      for (final key in VoiceLines.keys) {
        final n = VoiceLines.note(lang, key)!;
        expect(text, contains('key=$n\n'), reason: '$lang $key');
        expect(VoiceLines.seconds[n], inInclusiveRange(0.8, 15),
            reason: '$lang $key');
      }
    }
  });
}
