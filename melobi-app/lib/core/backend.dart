/// Shared contract between the UI and whatever makes the sound.
///
/// Two implementations exist: one drives the Max 9 patch over OSC, the other
/// plays on the device. The UI must not know which one is active.
library;

/// Names match the ids used by the Max patch and its OSC addresses.
enum InstrumentId { bau, tranh, sao, trung, trong, gong }

/// Order matches the `scale` tab in the Max patch (index is sent over OSC).
enum ScaleId { bac, nam, tayNguyen, unlocked }

/// Order matches the `<id>_src` tab in the Max patch.
enum LoopSource { a, b, mine }

enum TouchPhase { down, move, up }

/// One finger on a playing surface.
///
/// [x] and [y] are 0..1 in the *canonical* surface of the Max patch, not in
/// screen pixels. The UI may draw an instrument any way it likes, but must map
/// its zones back to this space so both backends choose the same step.
class TouchPoint {
  const TouchPoint(this.finger, this.phase, this.x, this.y);
  final int finger;
  final TouchPhase phase;
  final double x;
  final double y;
}

sealed class BackendEvent {
  const BackendEvent();
}

/// 16th-note position in the 2-bar loop, 0..31.
class StepEvent extends BackendEvent {
  const StepEvent(this.step);
  final int step;
}

/// A note sounded, from a finger or from the band. Used to animate.
class NoteEvent extends BackendEvent {
  const NoteEvent(this.instrument, this.step, this.velocity);
  final InstrumentId instrument;
  final int step;
  final int velocity;
}

/// Raw state number published by the patch as `<id>.recstate`.
class RecStateEvent extends BackendEvent {
  const RecStateEvent(this.instrument, this.state);
  final InstrumentId instrument;
  final int state;
}

/// Count-in number (4, 3, 2, 1) before recording.
class CountEvent extends BackendEvent {
  const CountEvent(this.instrument, this.count);
  final InstrumentId instrument;
  final int count;
}

abstract interface class MelobiBackend {
  Stream<BackendEvent> get events;

  Future<void> start();
  Future<void> dispose();

  void touch(InstrumentId id, TouchPoint point);

  /// The đàn bầu bending rod. Same coordinate rules as [touch].
  void rod(TouchPoint point);

  void setBandOn(InstrumentId id, bool on);
  void setSource(InstrumentId id, LoopSource source);
  void setRecord(InstrumentId id, bool on);
  void clearLoop(InstrumentId id);

  /// Ranges below are the ranges of the matching Max controls.
  void setVolume(InstrumentId id, int value);
  void setPlaying(bool playing);
  void setTempo(int bpm);
  void setKey(int index);
  void setScale(ScaleId scale);
  void setReverb(int value);
  void setMaster(int value);
  void setMetronome(bool on);
}
