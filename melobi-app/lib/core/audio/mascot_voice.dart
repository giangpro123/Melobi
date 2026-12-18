import 'dart:io';

import 'package:flutter/services.dart';

/// Spoken lines: Melobi the mascot (and the players' offer of help), read by
/// a soft northern (Hà Nội) female voice in Vietnamese, and the same voice in
/// English. Recorded once with `art/voice.py` and shipped as FLAC in
/// `assets/voice/<lang>/<key>.flac`; the keys are the l10n keys of the lines.
abstract interface class MascotVoice {
  /// Speaks line [key] in [lang] ('vi' or 'en'), cutting off any line still
  /// being spoken. Unknown lines are silent.
  void say(String lang, String key);

  /// True while a line is still being spoken.
  bool get speaking;

  /// The voice the app uses, if sound is up (set in `main`).
  static MascotVoice? instance;
}

/// The recorded lines and the sampler file that plays them: one key per line.
class VoiceLines {
  static const keys = [
    'mascotHello',
    'mascotDrag',
    'mascotPlay',
    'mascotTouch',
    'playerNeedHelp',
    'playerShowWhere',
    'factBau',
    'factTranh',
    'factSao',
    'factTrung',
    'factTrong',
    'factGong',
    'storyStart',
    'storyHelpBau',
    'storyHelpTranh',
    'storyHelpSao',
    'storyHelpTrung',
    'storyHelpTrong',
    'storyHelpGong',
    'lessonStart',
    'lessonGood',
    'lessonOops',
    'lessonInTimeOffer',
    'lessonInTimeStart',
    'lessonDone',
    'storyReplay',
    'storyConcert',
    'storyFreePlay',
    'storyWait',
  ];
  static const langs = ['vi', 'en'];

  /// Length of each recorded line in seconds (for [MascotVoice.speaking]),
  /// filled when the lines are written out.
  static final Map<int, double> seconds = {};

  /// The MIDI note that plays a line.
  static int? note(String lang, String key) {
    final l = langs.indexOf(lang), k = keys.indexOf(key);
    if (l < 0 || k < 0) return null;
    return 12 + l * 56 + k; // room for 56 lines per language
  }

  /// Copies the lines out of the app into [dir] and writes `voice.sfz`.
  /// Returns its path, or null when no line is bundled.
  static Future<String?> write(Directory dir, {AssetBundle? bundle}) async {
    final b = bundle ?? rootBundle;
    await dir.create(recursive: true);
    final regions = StringBuffer();
    for (final lang in langs) {
      for (final key in keys) {
        final name = '${lang}_$key.flac';
        final ByteData data;
        try {
          data = await b.load('assets/voice/$lang/$key.flac');
          await File('${dir.path}/$name').writeAsBytes(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        } catch (_) {
          continue; // not recorded (yet): that line stays silent
        }
        regions.writeln('<region> sample=$name key=${note(lang, key)}');
        seconds[note(lang, key)!] = _flacSeconds(data);
      }
    }
    if (regions.isEmpty) return null;
    final sfz = File('${dir.path}/voice.sfz');
    // One line at a time; a new line cuts the old one off quickly.
    await sfz.writeAsString('<global> loop_mode=one_shot polyphony=1 '
        'ampeg_release=0.08\n$regions');
    return sfz.path;
  }

  /// Duration from a FLAC STREAMINFO block (sample rate and total samples).
  static double _flacSeconds(ByteData d) {
    try {
      // 'fLaC', then the metadata block header (4 bytes), then STREAMINFO:
      // bytes 10..17 hold rate (20 bits), channels, bits, total samples (36).
      const o = 8 + 10;
      final b = [for (var i = 0; i < 8; i++) d.getUint8(o + i)];
      final rate = (b[0] << 12) | (b[1] << 4) | (b[2] >> 4);
      final total = ((b[3] & 0x0F) << 32) |
          (b[4] << 24) | (b[5] << 16) | (b[6] << 8) | b[7];
      return rate > 0 ? total / rate : 3;
    } catch (_) {
      return 3;
    }
  }
}
