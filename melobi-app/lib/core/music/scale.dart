import '../backend.dart';

/// `p key_and_scale` in Melobi.maxpat.
///
/// Key menu C D E F G A B -> `zl.lookup 0 2 4 5 7 -3 -1` (A and B sit below C).
const List<int> keyRoots = [0, 2, 4, 5, 7, -3, -1];

/// Scale tab -> the messages in `p key_and_scale`.
const Map<ScaleId, List<int>> scaleTables = {
  ScaleId.bac: [0, 2, 5, 7, 9],
  ScaleId.nam: [0, 3, 5, 7, 10],
  ScaleId.tayNguyen: [0, 4, 5, 7, 11],
  ScaleId.unlocked: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
};

/// Shared `nc.root` and `nc.scale` state.
class ScaleSettings {
  int root = 0;
  ScaleId scale = ScaleId.bac;

  List<int> get table => scaleTables[scale]!;

  void setKey(int index) => root = keyRoots[index.clamp(0, keyRoots.length - 1)];
}

/// `nc.scale <base> <flag>`: scale step -> MIDI note.
///
/// Flag 1: `base + root + 12 * (step div len) + table[step mod len]`.
/// Flag 0 (trống cơm): `step + 36`, the scale and key are ignored.
///
/// [free] is the per-instrument "free scale" switch, which is not in the Max
/// patch: it reads the step as a semitone offset (the chromatic table) so the
/// instrument is not locked to the chosen scale. The key still applies.
///
/// Free scale and [ScaleId.unlocked] use the same chromatic table and never
/// contradict each other: the global Unlocked scale (an adult setting, also
/// sent to Max) unlocks every instrument, the child's switch unlocks one
/// instrument on the device only (Max has no such switch). An instrument is
/// chromatic when either is on; the UI shows the switch as on and fixed while
/// the global scale is Unlocked.
int stepToMidi(
  int step, {
  required ScaleSettings settings,
  required int base,
  required bool followsScale,
  bool free = false,
}) {
  if (!followsScale) return step + 36;
  final table = free ? scaleTables[ScaleId.unlocked]! : settings.table;
  final len = table.length;
  final octave = _floorDiv(step, len);
  final index = step - octave * len;
  return base + settings.root + 12 * octave + table[index];
}

int _floorDiv(int a, int b) {
  final q = a ~/ b;
  return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
}
