import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/backend/backend_controller.dart';
import 'app/settings/settings_store.dart';
import 'core/audio/mascot_voice.dart';
import 'core/audio/sfizz_voice_sink.dart';
import 'core/local_backend.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsStore.load();
  final sink = SfizzVoiceSink();
  MascotVoice.instance = sink;
  final backend = BackendController(
    settings: settings,
    local: LocalBackend(sink: sink),
    progress: sink.progress, // subscribed before start(), so no event is lost
  );
  runApp(MelobiApp(settings: settings, backend: backend));
  await backend.start();
}
