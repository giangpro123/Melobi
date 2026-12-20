import 'backend.dart';

/// What the on-device engine asks the audio layer to do.
///
/// Mirrors the messages `nc.sound` sends to sfizz in the Max patch. The engine
/// decides *which* notes play and when; the sink only makes them sound.
abstract interface class VoiceSink {
  Future<void> load();
  Future<void> dispose();

  /// [midi] is a MIDI note number, [velocity] is 1..127.
  void noteOn(InstrumentId id, int midi, int velocity);
  void noteOff(InstrumentId id, int midi);
  void allNotesOff(InstrumentId id);

  /// Pitch bend for every sounding note of [id], in semitones.
  void bend(InstrumentId id, double semitones);

  /// Continuous breath/expression level, 0..1 (used by the sáo).
  void expression(InstrumentId id, double level);

  /// Ranges match the Max controls.
  void setVolume(InstrumentId id, int value);
  void setMaster(int value);
  void setReverb(int value);

  void click({required bool accent});

  /// The app went to the background: stop the audio device (no sound, no
  /// battery drain). Notes already sent are released.
  void suspend();

  /// The app is back: start the audio device again.
  void resume();
}
