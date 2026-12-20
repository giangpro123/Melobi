/// Port of Max's `funbuff` as used for the touch maps: [lookup] returns the
/// value stored at the greatest key that is <= the input.
class FunBuff {
  const FunBuff(this._keys, this._values);

  /// Builds from the `set` message layout: `x0 y0 x1 y1 ...`.
  factory FunBuff.fromSet(List<int> pairs) {
    assert(pairs.length.isEven);
    return FunBuff([
      for (var i = 0; i < pairs.length; i += 2) pairs[i],
    ], [
      for (var i = 1; i < pairs.length; i += 2) pairs[i],
    ]);
  }

  final List<int> _keys;
  final List<int> _values;

  int lookup(int x) {
    var result = _values.first;
    for (var i = 0; i < _keys.length; i++) {
      if (_keys[i] <= x) {
        result = _values[i];
      } else {
        break;
      }
    }
    return result;
  }
}

/// Canonical surface sizes: the arguments of `nc.touch <w> <h>`.
const int surfaceWidth = 540;
const int surfaceHeight = 304;
const int bauWidth = 460;
const int rodWidth = 76;

/// Normalised 0..1 position -> Max pixel (`* 1.` then `i`, which truncates).
int toPixel(double normalized, int size) => (normalized * size).truncate();

// `loadmess set ...` inside each `p touch_<id>`. Value -1 means no note.

/// bầu: pixel x -> step.
final FunBuff bauX = FunBuff.fromSet(
    [0, 0, 134, 1, 186, 2, 238, 3, 290, 4, 342, 5, 394, 6]);

/// tranh: pixel y -> string step (strings run across the surface).
final FunBuff tranhY = FunBuff.fromSet([
  0, -1, 45, 0, 59, 1, 72, 2, 85, 3, 98, 4, 111, 5, 125, 6, //
  138, 7, 151, 8, 164, 9, 177, 10, 191, 11, 204, 12, 217, 13, 230, 14,
  243, 15, 260, -1,
]);

/// sáo: pixel x -> hole step (high notes on the left).
final FunBuff saoX = FunBuff.fromSet(
    [0, 6, 78, 5, 142, 4, 209, 3, 261, 2, 316, 1, 396, 0]);

/// t'rưng: pixel y -> tube step.
final FunBuff trungY = FunBuff.fromSet([
  0, 0, 28, 1, 60, 2, 92, 3, 122, 4, 148, 5, 172, 6, 198, 7, 224, 8, 250, 9,
  275, 10,
]);

/// trống: pixel x -> column 0..3.
final FunBuff trongX = FunBuff.fromSet([0, 0, 123, 1, 268, 2, 412, 3]);

/// trống: pixel y -> 1 in the middle band (deep), 0 near the edges (bright).
final FunBuff trongY = FunBuff.fromSet([0, 0, 110, 1, 205, 0]);

/// trống: `column * 2 + centre` -> drum step.
final FunBuff trongStep =
    FunBuff.fromSet([0, 1, 1, 0, 2, 1, 3, 1, 4, 3, 5, 3, 6, 3, 7, 2]);

/// cồng chiêng: top row (y <= 104), pixel x -> gong index.
final FunBuff gongTopX = FunBuff.fromSet([0, -1, 147, 5, 191, 4, 240, 3, 303, 0]);

/// cồng chiêng: bottom row (y > 104), pixel x -> gong index.
final FunBuff gongBottomX = FunBuff.fromSet([0, -1, 160, 2, 214, 1, 304, 0]);

/// `> 104` in `p touch_gong`.
const int gongRowSplit = 104;
