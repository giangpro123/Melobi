/// One note of a pattern: scale step and velocity.
typedef StepVel = ({int step, int velocity});

/// Port of `coll <id>.loops.txt`.
///
/// Keys are `src * 32 + tick`: presets A and B at 0..63, the child's "Mine"
/// loop at 64..95. A key may hold several (step, velocity) pairs (chords).
class LoopTable {
  LoopTable([Map<int, List<StepVel>>? data])
      : _data = {
          if (data != null)
            for (final e in data.entries) e.key: List.of(e.value),
        };

  /// Parses the text of a coll file: `index, step vel [step vel ...];`.
  factory LoopTable.parse(String text) {
    final table = LoopTable();
    for (final raw in text.split(';')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final comma = line.indexOf(',');
      if (comma < 0) continue;
      final index = int.tryParse(line.substring(0, comma).trim());
      if (index == null) continue;
      final numbers = line
          .substring(comma + 1)
          .trim()
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .map(int.tryParse)
          .toList();
      if (numbers.contains(null)) continue;
      for (var i = 0; i + 1 < numbers.length; i += 2) {
        table.merge(index, numbers[i]!, numbers[i + 1]!);
      }
    }
    return table;
  }

  final Map<int, List<StepVel>> _data;

  /// What `coll` outputs for [index] (empty when the key does not exist).
  List<StepVel> lookup(int index) => _data[index] ?? const [];

  bool get isEmpty => _data.isEmpty;

  /// `merge index step vel`: append to the existing key, or create it.
  void merge(int index, int step, int velocity) {
    (_data[index] ??= []).add((step: step, velocity: velocity));
  }

  /// `remove index` for [count] keys from [from] (the looper's `uzi 32 64`).
  void removeRange(int from, int count) {
    for (var i = from; i < from + count; i++) {
      _data.remove(i);
    }
  }

  List<int> get keys => (_data.keys.toList()..sort());
}
