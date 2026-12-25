import 'dart:math';
import 'dart:typed_data';

import 'package:melobi/core/backend.dart';

/// Notes that both engines render: every kind of region is in here.
const soundCases = <(InstrumentId, int, int)>[
  (InstrumentId.bau, 76, 60), (InstrumentId.bau, 76, 120),
  (InstrumentId.tranh, 60, 60), (InstrumentId.tranh, 72, 110),
  (InstrumentId.sao, 76, 60), (InstrumentId.sao, 82, 120),
  (InstrumentId.trung, 67, 50), (InstrumentId.trung, 72, 110),
  (InstrumentId.trong, 36, 100), (InstrumentId.trong, 37, 100),
  (InstrumentId.trong, 38, 50), (InstrumentId.trong, 39, 100),
  (InstrumentId.gong, 40, 100), (InstrumentId.gong, 48, 60), //
];

const soundRate = 48000;

/// Level in dB of the first 100 ms, of 0.1-0.5 s and of 0.5-1.5 s, then the
/// brightness (dB of the sample-to-sample change against the level).
List<double> measure(Float32List left, Float32List right) {
  double db(int from, int to, {bool change = false}) {
    var sum = 0.0;
    for (var i = max(from, 1); i < to; i++) {
      for (final s in [left, right]) {
        final v = change ? s[i] - s[i - 1] : s[i];
        sum += v * v;
      }
    }
    return 10 * log(sum / (2 * (to - from)) + 1e-12) / ln10;
  }

  const r = soundRate;
  final body = db(0, r ~/ 2);
  return [
    db(0, r ~/ 10),
    db(r ~/ 10, r ~/ 2),
    db(r ~/ 2, r * 3 ~/ 2),
    db(0, r ~/ 2, change: true) - body,
  ];
}
