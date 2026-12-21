import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import '../../core/audio/instrument_assets.dart' show LoadProgress;
import '../../core/backend.dart';
import '../../core/local_backend.dart';
import '../../core/music/looper.dart';
import '../../core/max/max_backend.dart';
import '../settings/settings_store.dart';

typedef MaxBackendFactory = MaxBackend Function(String host);

/// Owns the sound backends and keeps them in step with [SettingsStore].
///
/// The [LocalBackend] (sfizz on the device) is always there. When Adult Mode
/// holds a valid Max host IP, a [MaxBackend] is started and becomes [backend]
/// instead; the local one is stopped but stays loaded, so clearing the host
/// switches back at once.
///
/// Settings are pushed as differences only: `setKey` and `setScale` release
/// held notes, so re-sending an unchanged value is not harmless.
class BackendController extends ChangeNotifier with WidgetsBindingObserver {
  BackendController({
    required this.settings,
    required this.local,
    Stream<LoadProgress>? progress,
    MaxBackendFactory? maxFactory,
  }) : _maxFactory = maxFactory ?? ((host) => MaxBackend(manualHost: host)) {
    _progressSub = progress?.listen((p) {
      _progress = p.fraction;
      _notify();
    });
  }

  final SettingsStore settings;
  final LocalBackend local;
  final MaxBackendFactory _maxFactory;

  StreamSubscription<LoadProgress>? _progressSub;
  MaxBackend? _max;
  String _maxHost = '';
  Future<void>? _maxOp;

  double _progress = 0;
  bool _ready = false;
  bool _playing = false;
  bool _disposed = false;
  Object? _error;

  /// Values last sent to [backend], by name.
  final Map<String, Object> _sent = {};

  /// Free-scale values last sent to [local] (Max has no such switch).
  final Map<InstrumentId, bool> _sentFree = {};

  /// What the screens talk to.
  MelobiBackend get backend => _max ?? local;

  /// The Max link while one is in use.
  MaxBackend? get max => _max;

  /// Start-up progress of the local instruments, 0..1.
  double get progress => _progress;

  /// True once the local backend has finished starting (or failed to).
  bool get ready => _ready;

  /// Why the device's sound failed to start, if it did.
  Object? get error => _error;

  /// The stage's band play/stop state.
  bool get playing => _playing;

  /// Loads the instruments, pushes the settings, then follows them.
  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      await local.start();
    } catch (e, st) {
      _error = e;
      debugPrint('Melobi: local sound failed to start: $e\n$st');
    }
    if (_disposed) return;
    _ready = true;
    _push(force: true);
    _pushSources();
    settings.addListener(_onSettings);
    _notify();
    _syncMax();
  }

  /// Players standing on the stage. Only they play when the band plays.
  /// Two start there so the first press of play already makes music.
  final Set<InstrumentId> _onStage = {InstrumentId.bau, InstrumentId.tranh};

  Set<InstrumentId> get onStage => Set.unmodifiable(_onStage);

  /// Puts a player on the stage or back in the waiting row. While the band
  /// plays, the player's loop starts or stops with it.
  void setOnStage(InstrumentId id, bool on) {
    final changed = on ? _onStage.add(id) : _onStage.remove(id);
    if (!changed) return;
    if (_playing) backend.setBandOn(id, on);
    _notify();
  }

  /// Which loop each player plays in the band (default: pattern 1).
  final Map<InstrumentId, LoopSource> _sources = {
    for (final id in InstrumentId.values) id: LoopSource.a,
  };

  LoopSource sourceOf(InstrumentId id) => _sources[id]!;

  /// Picks the loop [id] plays; the engine applies it on the next 16th.
  void setSource(InstrumentId id, LoopSource source) {
    if (_sources[id] == source) return;
    _sources[id] = source;
    backend.setSource(id, source);
    _notify();
  }

  /// a -> b -> mine -> a. "Mine" is skipped while the child has not recorded
  /// anything (only the on-device backend can tell; Max never offers it).
  void cycleSource(InstrumentId id) {
    final hasMine = backend == local && local.hasRecording(id);
    var next = switch (sourceOf(id)) {
      LoopSource.a => LoopSource.b,
      LoopSource.b => LoopSource.mine,
      LoopSource.mine => LoopSource.a,
    };
    if (next == LoopSource.mine && !hasMine) next = LoopSource.a;
    setSource(id, next);
  }

  void _pushSources() {
    if (!_ready || _disposed) return;
    for (final e in _sources.entries) {
      backend.setSource(e.key, e.value);
    }
  }

  /// The 32 sixteenth steps of [id]'s loop [source] (true where a note
  /// falls), read from the device engine's loop table: the same patterns
  /// Max plays.
  List<bool> patternOf(InstrumentId id, LoopSource source) {
    final table = local.engine.engine(id).looper.table;
    final base = source.index * Looper.loopSteps;
    return [
      for (var i = 0; i < Looper.loopSteps; i++)
        table.lookup(base + i).isNotEmpty,
    ];
  }

  /// The stage's play seal: the loops of the players on stage, and the clock.
  void setBandPlaying(bool on) {
    for (final id in InstrumentId.values) {
      backend.setBandOn(id, on && _onStage.contains(id));
    }
    backend.setPlaying(on);
    _playing = on;
    debugPrint('[melobi] band ${on ? 'PLAY' : 'STOP'} on '
        '${backend.runtimeType}, stage: ${_onStage.map((e) => e.name).join(',')}');
    _notify();
  }

  bool _metronome = false;

  /// The metronome click (follows the band clock).
  bool get metronome => _metronome;

  void setMetronome(bool on) {
    _metronome = on;
    backend.setMetronome(on);
    _notify();
  }

  /// Background: the band stops and the device's audio pauses (it would
  /// otherwise keep playing and drain the battery). Back in front: the audio
  /// device starts again; the band stays stopped until play is pressed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    switch (state) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        if (_playing) setBandPlaying(false);
        local.suspendAudio();
      case AppLifecycleState.resumed:
        local.resumeAudio();
      default:
    }
  }

  void _onSettings() {
    _push();
    _syncMax();
  }

  void _push({bool force = false}) {
    if (!_ready || _disposed) return;
    final b = backend;
    void send(String name, Object value, void Function() apply) {
      if (!force && _sent[name] == value) return;
      _sent[name] = value;
      apply();
    }

    final s = settings;
    send('tempo', s.tempo, () => b.setTempo(s.tempo));
    send('key', s.key, () => b.setKey(s.key));
    send('scale', s.scale, () => b.setScale(s.scale));
    send('reverb', s.reverb, () => b.setReverb(s.reverb));
    send('master', s.master, () => b.setMaster(s.master));
    if (force) b.setMetronome(_metronome);
    for (final id in InstrumentId.values) {
      final v = s.volume(id);
      send('volume.${id.name}', v, () => b.setVolume(id, v));
      final free = s.freeScale(id);
      if (force || _sentFree[id] != free) {
        _sentFree[id] = free;
        local.setFreeScale(id, free);
      }
    }
  }

  /// Starts, swaps or drops the Max link to match [SettingsStore.maxHost].
  /// Runs one change at a time: UDP 7401 must be free before the next bind.
  void _syncMax() {
    final raw = settings.maxHost;
    // No Max link in the browser: it cannot open UDP sockets.
    final host =
        kIsWeb || InternetAddress.tryParse(raw) == null ? '' : raw;
    if (host == _maxHost) return;
    _maxHost = host;
    _maxOp = (_maxOp ?? Future<void>.value())
        .then((_) => _switchMax(host))
        .catchError((Object e) => debugPrint('Melobi: Max switch failed: $e'));
  }

  Future<void> _switchMax(String host) async {
    if (_disposed || host != _maxHost) return;
    final old = _max;
    if (old != null) {
      _max = null; // calls go to the local backend from here on
      await old.dispose();
    }
    if (host.isNotEmpty) {
      final next = _maxFactory(host);
      try {
        await next.start();
      } catch (e) {
        debugPrint('Melobi: Max link failed to start: $e');
        await next.dispose();
        return _becameActive();
      }
      if (_disposed || host != _maxHost) {
        await next.dispose();
        return;
      }
      local.setPlaying(false);
      _max = next;
    }
    _becameActive();
  }

  /// A different backend is active: send it the whole state.
  void _becameActive() {
    if (_disposed) return;
    _playing = false;
    _sent.clear();
    _push(force: true);
    _pushSources();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Stops everything and disposes the controller (do not call [dispose] too).
  Future<void> shutdown() async {
    if (_disposed) return;
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    settings.removeListener(_onSettings);
    // Not awaited: nothing to wait for, and a broadcast stream's cancel
    // future lives in the root zone, which stalls fake-async widget tests.
    unawaited(_progressSub?.cancel());
    final pending = _maxOp;
    if (pending != null) await pending;
    await _max?.dispose();
    _max = null;
    await local.dispose();
    dispose();
  }
}

/// Gives screens the [BackendController]; they rebuild when the active
/// backend or the loading state changes.
class BackendScope extends InheritedNotifier<BackendController> {
  const BackendScope({
    super.key,
    required BackendController controller,
    required super.child,
  }) : super(notifier: controller);

  static BackendController of(BuildContext context) => maybeOf(context)!;

  static BackendController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BackendScope>()?.notifier;
}
