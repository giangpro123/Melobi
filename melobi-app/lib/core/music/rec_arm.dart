/// Port of `nc.recarm`: the Rec button state machine.
///
/// The state is `recstate * 100`: 0 idle, 100 armed (waits for a bar line),
/// 200 count-in (4-3-2-1, one bar), 300 recording bar 1, 400 recording bar 2.
/// Every transition happens on a step that is a multiple of 16 (a bar line),
/// found with `sel 100 200 204 208 212 300 400` on `state + step % 16`.
class RecArm {
  RecArm({
    required this.onRecState,
    required this.onCount,
    required this.onClick,
    required this.clearLoop,
    required this.setRecording,
    required this.selectMine,
  });

  /// `s <id>.recstate` (the value is state / 100).
  final void Function(int recstate) onRecState;

  /// `s <id>.count`: 4, 3, 2, 1, then 0 when recording starts, -1 when done.
  final void Function(int count) onCount;

  /// `s nc.click`: the count-in beat; accent on the first beat of a bar.
  final void Function(bool accent) onClick;

  /// Messages sent to `nc.looper`.
  final void Function() clearLoop; // clear
  final void Function(bool on) setRecording; // rec 0 / rec 1
  final void Function() selectMine; // src 2

  int _state = 0;

  int get state => _state;

  void _set(int value) {
    _state = value;
    onRecState(value ~/ 100);
  }

  /// The Rec button (`rec 1` / `rec 0` on `<id>.ctl`).
  void setRec(bool on) {
    if (on) {
      _set(100);
    } else {
      _set(0);
      setRecording(false);
    }
  }

  /// `r nc.step`.
  void onStep(int step) {
    final tick = step % 16;
    switch (_state + tick) {
      case 100:
        onCount(4);
        _set(200);
      case 200:
        // t b b b b, right to left: clear, rec 1, count 0, state 300.
        clearLoop();
        setRecording(true);
        onCount(0);
        _set(300);
      case 204:
        onCount(3);
      case 208:
        onCount(2);
      case 212:
        onCount(1);
      case 300:
        _set(400);
      case 400:
        selectMine();
        // `set 0` on the UI Rec button: no output, nothing to do here.
        onCount(-1);
        _set(0);
        setRecording(false);
    }
    // Count-in click: every beat while state >= 200, accent on the bar line.
    if (_state >= 200 && step % 4 == 0) onClick(tick == 0);
  }
}
