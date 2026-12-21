import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Writes the metronome's two short beeps and the `.sfz` that plays them.
///
/// Accent is MIDI note [accentNote], the ordinary beat is [beatNote].
class ClickSound {
  static const accentNote = 72;
  static const beatNote = 60;
  static const _rate = 44100;

  /// Returns the path of `click.sfz` inside [dir].
  static Future<String> write(Directory dir) async {
    await dir.create(recursive: true);
    await File(
      '${dir.path}/click_accent.wav',
    ).writeAsBytes(_beep(1800, 0.045, 0.5));
    await File(
      '${dir.path}/click_beat.wav',
    ).writeAsBytes(_beep(1100, 0.04, 0.35));
    final sfz = File('${dir.path}/click.sfz');
    await sfz.writeAsString(
      '<global> loop_mode=one_shot polyphony=4\n'
      '<region> sample=click_accent.wav key=$accentNote\n'
      '<region> sample=click_beat.wav key=$beatNote\n',
    );
    return sfz.path;
  }

  /// A sine burst with a fast fade, as 16-bit mono WAV.
  static Uint8List _beep(double hz, double seconds, double level) {
    final n = (_rate * seconds).round();
    final out = ByteData(44 + n * 2);
    void tag(int at, String s) {
      for (var i = 0; i < 4; i++) {
        out.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    out.setUint32(4, 36 + n * 2, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    out.setUint32(16, 16, Endian.little);
    out.setUint16(20, 1, Endian.little); // PCM
    out.setUint16(22, 1, Endian.little); // mono
    out.setUint32(24, _rate, Endian.little);
    out.setUint32(28, _rate * 2, Endian.little);
    out.setUint16(32, 2, Endian.little);
    out.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    out.setUint32(40, n * 2, Endian.little);
    for (var i = 0; i < n; i++) {
      final fade = pow(1 - i / n, 2);
      final v = sin(2 * pi * hz * i / _rate) * fade * level;
      out.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }
}
