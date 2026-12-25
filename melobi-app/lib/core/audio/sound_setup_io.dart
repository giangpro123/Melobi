import '../voice_sink.dart';
import 'mascot_voice.dart';
import 'sfizz_voice_sink.dart';

/// The sink, its voice, and its start-up progress.
(VoiceSink, MascotVoice, Stream<LoadProgress>) createSound() {
  final sink = SfizzVoiceSink();
  return (sink, sink, sink.progress);
}
