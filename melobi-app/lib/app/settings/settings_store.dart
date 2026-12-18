import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/backend.dart';

/// All persisted app settings. A plain [ChangeNotifier]: no extra dependency,
/// and screens rebuild through [SettingsScope].
class SettingsStore extends ChangeNotifier {
  SettingsStore._(this._prefs);

  static Future<SettingsStore> load() async =>
      SettingsStore._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  // Ranges and defaults follow the matching Max controls (Melobi.maxpat):
  // tempo slider 0..80 + 60 = 60..140 BPM, loadmess 32 -> 92 BPM; key umenu
  // C D E F G A B (0..6); scale tab Bắc, Nam, Tây Nguyên, Unlocked; reverb
  // loadmess 20, master 100, each instrument's vol 100 (nc.controls), all 0..127.
  static const tempoMin = 60, tempoMax = 140, tempoDefault = 92;
  static const keyCount = 7;
  static const levelMax = 127;
  static const reverbDefault = 20, masterDefault = 100, volumeDefault = 100;
  static const supportedLanguages = ['vi', 'en'];

  String get language {
    final v = _prefs.getString('language');
    return supportedLanguages.contains(v) ? v! : 'vi';
  }

  int get tempo =>
      (_prefs.getInt('tempo') ?? tempoDefault).clamp(tempoMin, tempoMax);
  int get key => (_prefs.getInt('key') ?? 0).clamp(0, keyCount - 1);
  ScaleId get scale {
    final i = _prefs.getInt('scale') ?? 0;
    return ScaleId.values[i.clamp(0, ScaleId.values.length - 1)];
  }

  int get reverb => _prefs.getInt('reverb') ?? reverbDefault;
  int get master => _prefs.getInt('master') ?? masterDefault;
  String get maxHost => _prefs.getString('maxHost') ?? '';

  /// Per-instrument volume, the `<id>_vol` slider in Max.
  int volume(InstrumentId id) =>
      _prefs.getInt('volume.${id.name}') ?? volumeDefault;

  /// The child's per-instrument "free scale" switch. Not the same thing as
  /// [ScaleId.unlocked]: see `stepToMidi` in `core/music/scale.dart`.
  bool freeScale(InstrumentId id) =>
      _prefs.getBool('freeScale.${id.name}') ?? false;
  bool hintSeen(InstrumentId id) =>
      _prefs.getBool('hintSeen.${id.name}') ?? false;

  Future<void> setLanguage(String v) => _set('language', v);
  Future<void> setTempo(int v) => _set('tempo', v.clamp(tempoMin, tempoMax));
  Future<void> setKey(int v) => _set('key', v.clamp(0, keyCount - 1));
  Future<void> setScale(ScaleId v) => _set('scale', v.index);
  Future<void> setReverb(int v) => _set('reverb', v.clamp(0, levelMax));
  Future<void> setMaster(int v) => _set('master', v.clamp(0, levelMax));
  Future<void> setVolume(InstrumentId id, int v) =>
      _set('volume.${id.name}', v.clamp(0, levelMax));
  Future<void> setMaxHost(String v) => _set('maxHost', v.trim());
  Future<void> setFreeScale(InstrumentId id, bool v) =>
      _set('freeScale.${id.name}', v);
  Future<void> markHintSeen(InstrumentId id) =>
      _set('hintSeen.${id.name}', true);

  // --- Story: "help the musicians" ---

  /// The order Melobi suggests: the beat first (drum, gongs), then the
  /// bamboo, then the strings and the flute on top.
  static const storyOrder = [
    InstrumentId.trong,
    InstrumentId.gong,
    InstrumentId.trung,
    InstrumentId.bau,
    InstrumentId.tranh,
    InstrumentId.sao,
  ];

  /// Stars (1..3) a musician got, or 0 if the child has not helped them yet.
  int storyStars(InstrumentId id) => _prefs.getInt('story.${id.name}') ?? 0;
  bool storyDone(InstrumentId id) => storyStars(id) > 0;
  Set<InstrumentId> get storyDoneSet => {
    for (final id in InstrumentId.values)
      if (storyDone(id)) id,
  };

  /// The next musician Melobi asks for, or null when all are done.
  InstrumentId? get storyNext =>
      storyOrder.where((id) => !storyDone(id)).firstOrNull;

  /// True once the concert has been heard: the stage is then free play.
  bool get storyFinished => _prefs.getBool('story.finished') ?? false;

  /// Keeps the best stars of every try.
  Future<void> completeStory(InstrumentId id, int stars) => _set(
    'story.${id.name}',
    stars.clamp(1, 3) > storyStars(id) ? stars.clamp(1, 3) : storyStars(id),
  );
  Future<void> finishStory() => _set('story.finished', true);
  Future<void> resetStory() async {
    for (final id in InstrumentId.values) {
      await _prefs.remove('story.${id.name}');
    }
    await _prefs.remove('story.finished');
    notifyListeners();
  }

  // --- PIN (stored as salted SHA-256, never in clear) ---

  bool get hasPin => _prefs.getString('pinHash') != null;

  static String _hash(String salt, String pin) =>
      sha256.convert('$salt:$pin'.codeUnits).toString();

  Future<void> setPin(String pin) async {
    final rnd = Random.secure();
    final salt = List.generate(
      16,
      (_) => rnd.nextInt(256),
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await _prefs.setString('pinSalt', salt);
    await _prefs.setString('pinHash', _hash(salt, pin));
    notifyListeners();
  }

  bool verifyPin(String pin) {
    final salt = _prefs.getString('pinSalt');
    final hash = _prefs.getString('pinHash');
    return salt != null && hash != null && _hash(salt, pin) == hash;
  }

  Future<void> _set(String k, Object v) async {
    switch (v) {
      case bool b:
        await _prefs.setBool(k, b);
      case int i:
        await _prefs.setInt(k, i);
      case String s:
        await _prefs.setString(k, s);
    }
    notifyListeners();
  }
}
