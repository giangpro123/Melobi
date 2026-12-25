import '../voice_sink.dart';
import 'instrument_assets.dart';
import 'mascot_voice.dart';
import 'web/web_voice_sink.dart';

/// The sink, its voice, and its start-up progress.
(VoiceSink, MascotVoice, Stream<LoadProgress>) createSound() {
  final sink = WebVoiceSink();
  return (sink, sink, sink.progress);
}
