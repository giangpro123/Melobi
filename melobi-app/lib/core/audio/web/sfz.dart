import 'dart:math' as math;

/// The small part of the SFZ format that Melobi's instruments use.
///
/// `<control>` sets `default_path`; `<global>` and `<group>` give defaults
/// that each `<region>` inherits. An opcode outside [supported] is reported by
/// [unsupported], so a new instrument cannot quietly sound wrong.
class SfzInstrument {
  SfzInstrument(this.regions, this.polyphony);
  final List<SfzRegion> regions;
  final int polyphony;

  /// Every opcode the web player follows.
  static const supported = {
    'default_path', 'sample', 'key', 'lokey', 'hikey', 'pitch_keycenter',
    'lovel', 'hivel', 'transpose', 'tune', 'volume', 'amp_veltrack',
    'loop_mode', 'polyphony', 'offset', 'seq_length', 'seq_position',
    'ampeg_attack', 'ampeg_hold', 'ampeg_decay', 'ampeg_sustain',
    'ampeg_release', 'fil_type', 'cutoff', 'fil_veltrack',
    'eq1_freq', 'eq1_bw', 'eq1_gain', 'bend_up', 'bend_down', //
  };

  /// Opcodes in [text] that the web player would ignore.
  static Set<String> unsupported(String text) => {
    for (final line in text.split('\n'))
      for (final m in _token.allMatches(line.split('//').first))
        if (!supported.contains(m.group(1))) m.group(1)!,
  };

  static final _token = RegExp(r'([a-z0-9_]+)=(\S+)');

  factory SfzInstrument.parse(String text) {
    var path = '';
    var section = '';
    final global = <String, String>{};
    final group = <String, String>{};
    final regions = <SfzRegion>[];
    for (var line in text.split('\n')) {
      final c = line.indexOf('//');
      if (c >= 0) line = line.substring(0, c);
      for (final part in RegExp(r'(<\w+>)|([^<]+)').allMatches(line)) {
        final header = part.group(1);
        if (header != null) {
          section = header;
          if (section == '<group>') group.clear();
          continue;
        }
        final ops = {
          for (final m in _token.allMatches(part.group(2)!))
            m.group(1)!: m.group(2)!,
        };
        switch (section) {
          case '<control>':
            path = ops['default_path'] ?? path;
          case '<global>':
            global.addAll(ops);
          case '<group>':
            group.addAll(ops);
          case '<region>':
            regions.add(SfzRegion({...global, ...group, ...ops}, path));
        }
      }
    }
    return SfzInstrument(
      regions,
      int.tryParse(global['polyphony'] ?? '') ?? 32,
    );
  }
}

class SfzRegion {
  SfzRegion(Map<String, String> o, String path)
    : sample = '$path${o['sample']}',
      lokey = _key(o['lokey'] ?? o['key']) ?? 0,
      hikey = _key(o['hikey'] ?? o['key']) ?? 127,
      keycenter = _key(o['pitch_keycenter'] ?? o['key']) ?? 60,
      lovel = int.tryParse(o['lovel'] ?? '') ?? 1,
      hivel = int.tryParse(o['hivel'] ?? '') ?? 127,
      transpose = int.tryParse(o['transpose'] ?? '') ?? 0,
      tune = double.tryParse(o['tune'] ?? '') ?? 0,
      gain = math
          .pow(10, (double.tryParse(o['volume'] ?? '') ?? 0) / 20)
          .toDouble(),
      velTrack = (double.tryParse(o['amp_veltrack'] ?? '') ?? 100) / 100,
      oneShot = o['loop_mode'] == 'one_shot',
      attack = double.tryParse(o['ampeg_attack'] ?? '') ?? 0,
      hold = double.tryParse(o['ampeg_hold'] ?? '') ?? 0,
      decay = double.tryParse(o['ampeg_decay'] ?? '') ?? 0,
      sustain = (double.tryParse(o['ampeg_sustain'] ?? '') ?? 100) / 100,
      release = double.tryParse(o['ampeg_release'] ?? '') ?? 0.001,
      offset = int.tryParse(o['offset'] ?? '') ?? 0,
      cutoff = double.tryParse(o['cutoff'] ?? ''),
      filVeltrack = double.tryParse(o['fil_veltrack'] ?? '') ?? 0,
      highpass = (o['fil_type'] ?? '').startsWith('hpf'),
      eqFreq = double.tryParse(o['eq1_freq'] ?? ''),
      eqGain = double.tryParse(o['eq1_gain'] ?? '') ?? 0,
      eqBandwidth = double.tryParse(o['eq1_bw'] ?? '') ?? 1,
      bendUp = (double.tryParse(o['bend_up'] ?? '') ?? 200) / 100,
      bendDown = (double.tryParse(o['bend_down'] ?? '') ?? -200) / 100,
      seqLength = int.tryParse(o['seq_length'] ?? '') ?? 1,
      seqPosition = int.tryParse(o['seq_position'] ?? '') ?? 1;

  final String sample;
  final int lokey, hikey, keycenter, lovel, hivel, transpose, offset;
  final double tune, gain, velTrack, attack, hold, decay, sustain, release;
  final double? cutoff;
  final double filVeltrack;

  /// `hpf_*` instead of the default low-pass.
  final bool highpass;

  /// One peaking band; the width is in octaves.
  final double? eqFreq;
  final double eqGain, eqBandwidth;

  /// Pitch-wheel reach in semitones ([bendDown] is negative).
  final double bendUp, bendDown;
  final bool oneShot;
  final int seqLength, seqPosition;

  bool matches(int key, int vel, int seq) =>
      key >= lokey &&
      key <= hikey &&
      vel >= lovel &&
      vel <= hivel &&
      ((seq - 1) % seqLength) + 1 == seqPosition;

  /// sfizz's default curve: quieter with softer hits, by [velTrack].
  double velocityGain(int vel) {
    final v = vel / 127;
    return (1 - velTrack) + velTrack * v * v;
  }

  static const _names = {
    'c': 0,
    'd': 2,
    'e': 4,
    'f': 5,
    'g': 7,
    'a': 9,
    'b': 11,
  };

  /// A MIDI number, or a note name such as `c#4` (c4 = 60).
  static int? _key(String? s) {
    if (s == null) return null;
    final n = int.tryParse(s);
    if (n != null) return n;
    final m = RegExp(r'^([a-gA-G])([#b]?)(-?\d)$').firstMatch(s);
    if (m == null) return null;
    var k = _names[m.group(1)!.toLowerCase()]!;
    if (m.group(2) == '#') k++;
    if (m.group(2) == 'b') k--;
    return (int.parse(m.group(3)!) + 1) * 12 + k;
  }
}
