library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../backend.dart';
import 'osc.dart';
import 'osc_transport.dart';

/// Where the app stands with the Max host.
enum MaxConnection {
  /// No beacon yet (or a manual host that has not answered yet).
  searching,

  /// Heard the host within the last few beacon intervals.
  connected,

  /// Was connected, then went quiet for [MaxBackend.missedBeacons] beacons.
  lost,
}

/// Finds the address this device should tell Max to send feedback to.
typedef LocalAddressResolver = Future<String?> Function(InternetAddress host);

/// Picks a non-loopback IPv4 address of this device, preferring the one on the
/// same /24 as [host]. Loopback hosts answer with `127.0.0.1`.
Future<String?> defaultLocalAddress(InternetAddress host) async {
  if (host.isLoopback) return InternetAddress.loopbackIPv4.address;
  final ifaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLoopback: false,
  );
  final all = [for (final i in ifaces) ...i.addresses.map((a) => a.address)];
  if (all.isEmpty) return null;
  final prefix = host.address.split('.').take(3).join('.');
  return all.firstWhere((a) => a.startsWith('$prefix.'), orElse: () => all.first);
}

/// Drives the Max 9 patch over OSC (see `Melobi/nc.app.maxpat`).
///
/// The patch listens on UDP 7400 and beacons `/band/hello 1` to
/// 255.255.255.255:7401 once a second. We learn the host from the beacon's
/// source address, or from [setManualHost] (iOS blocks broadcast). We then tell
/// Max where to send feedback with `/band/hello <our ip>`; Max keeps a single
/// feedback host, so the last app to say hello gets the feedback.
class MaxBackend implements MelobiBackend {
  MaxBackend({
    OscTransport? transport,
    this.hostPort = 7400,
    this.beaconInterval = const Duration(seconds: 1),
    this.missedBeacons = 3,
    LocalAddressResolver? localAddress,
    String? manualHost,
  })  : _transport = transport ?? UdpOscTransport(),
        _localAddress = localAddress ?? defaultLocalAddress {
    if (manualHost != null) _host = InternetAddress.tryParse(manualHost);
  }

  final OscTransport _transport;
  final LocalAddressResolver _localAddress;
  final int hostPort;
  final Duration beaconInterval;

  /// Silence for this many [beaconInterval]s means the host is gone.
  final int missedBeacons;

  final _events = StreamController<BackendEvent>.broadcast();
  final _states = StreamController<MaxConnection>.broadcast();
  StreamSubscription<OscDatagram>? _sub;
  Timer? _timer;

  InternetAddress? _host;
  DateTime? _lastHeard;
  MaxConnection _state = MaxConnection.searching;
  bool _started = false;
  bool _disposed = false;

  @override
  Stream<BackendEvent> get events => _events.stream;

  MaxConnection get connection => _state;
  Stream<MaxConnection> get connectionChanges => _states.stream;

  /// The host in use: entered by hand or learned from the beacon.
  InternetAddress? get host => _host;

  /// The local UDP port in use (7401 unless a test asks for another).
  int get localPort => _transport.port;

  @override
  Future<void> start() async {
    if (_started) return;
    _started = true;
    await _transport.bind();
    _sub = _transport.datagrams.listen(_onDatagram);
    _timer = Timer.periodic(beaconInterval, (_) => _tick());
    _setState(MaxConnection.searching);
    if (_host != null) _hello();
  }

  /// Use [ip] instead of waiting for the beacon (or forget it with null).
  void setManualHost(String? ip) {
    final addr = ip == null || ip.trim().isEmpty
        ? null
        : InternetAddress.tryParse(ip.trim());
    if (ip != null && ip.trim().isNotEmpty && addr == null) return;
    _host = addr;
    _lastHeard = null;
    _setState(MaxConnection.searching);
    if (_started && addr != null) _hello();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    await _sub?.cancel();
    await _transport.close();
    await _events.close();
    await _states.close();
  }

  // ---- incoming -----------------------------------------------------------

  void _onDatagram(OscDatagram d) {
    final List<OscMessage> msgs;
    try {
      msgs = decodeOscPacket(d.data);
    } on OscFormatException {
      return;
    }
    for (final m in msgs) {
      _handle(m, d.from);
    }
  }

  void _handle(OscMessage m, InternetAddress from) {
    final isHello = m.address == '/band/hello';
    if (_host == null) {
      if (!isHello) return;
      _host = from; // learned from the beacon's source address
      _hello();
    } else if (from.address != _host!.address) {
      return; // someone else on the network
    }
    _lastHeard = DateTime.now();
    if (_state != MaxConnection.connected) {
      _setState(MaxConnection.connected);
    }
    final e = decodeBackendEvent(m);
    if (e != null && !_events.isClosed) _events.add(e);
  }

  /// Maps one patch message to an event, or null for beacons and unknowns.
  static BackendEvent? decodeBackendEvent(OscMessage m) {
    final parts = m.address.split('/');
    if (parts.length != 3 || parts[0].isNotEmpty) return null;
    final ints = [for (final a in m.args) if (a is num) a.round()];
    if (parts[1] == 'band') {
      if (parts[2] == 'step' && ints.isNotEmpty) return StepEvent(ints[0]);
      return null;
    }
    final id = _idByName[parts[1]];
    if (id == null) return null;
    switch (parts[2]) {
      case 'note':
        if (ints.length < 2) return null;
        return NoteEvent(id, ints[0], ints[1]);
      case 'recstate':
        return ints.isEmpty ? null : RecStateEvent(id, ints[0]);
      case 'count':
        return ints.isEmpty ? null : CountEvent(id, ints[0]);
    }
    return null;
  }

  static final _idByName = {for (final i in InstrumentId.values) i.name: i};

  // ---- connection watchdog ------------------------------------------------

  void _tick() {
    final heard = _lastHeard;
    final limit = beaconInterval * missedBeacons;
    if (_state == MaxConnection.connected &&
        heard != null &&
        DateTime.now().difference(heard) > limit) {
      _setState(MaxConnection.lost);
    }
    // Not connected: keep claiming the feedback host (Max may have been
    // restarted, or another app may have taken the single feedback slot).
    if (_state != MaxConnection.connected && _host != null) _hello();
  }

  void _setState(MaxConnection s) {
    if (s == _state) return;
    _state = s;
    if (!_states.isClosed) _states.add(s);
  }

  Future<void> _hello() async {
    final host = _host;
    if (host == null) return;
    final me = await _localAddress(host);
    if (me == null || _disposed) return;
    _send('/band/hello', [me]);
  }

  // ---- outgoing -----------------------------------------------------------

  void _send(String address, [List<Object> args = const []]) {
    final host = _host;
    if (host == null || _disposed || !_started) return;
    _transport.send(OscMessage(address, args).encode(), host, hostPort);
  }

  static double _unit(double v) => v.isNaN ? 0.0 : v.clamp(0.0, 1.0);

  /// `nc.touch` reads `x y finger state`: x, y 0..1 (it multiplies by the
  /// surface size), finger clipped 0..4, state 1 down, 2 move, 0 up.
  List<Object> _touchArgs(TouchPoint p) => [
        _unit(p.x),
        _unit(p.y),
        p.finger.clamp(0, 4),
        switch (p.phase) {
          TouchPhase.down => 1,
          TouchPhase.move => 2,
          TouchPhase.up => 0,
        },
      ];

  @override
  void touch(InstrumentId id, TouchPoint point) =>
      _send('/${id.name}/touch', _touchArgs(point));

  @override
  void rod(TouchPoint point) => _send('/bau/rod', _touchArgs(point));

  @override
  void setBandOn(InstrumentId id, bool on) =>
      _send('/${id.name}/on', [on ? 1 : 0]);

  @override
  void setSource(InstrumentId id, LoopSource source) =>
      _send('/${id.name}/src', [source.index]);

  @override
  void setRecord(InstrumentId id, bool on) =>
      _send('/${id.name}/rec', [on ? 1 : 0]);

  /// Sent with an argument because the patch's `zl.join` keeps the last args.
  @override
  void clearLoop(InstrumentId id) => _send('/${id.name}/clear', [1]);

  @override
  void setVolume(InstrumentId id, int value) =>
      _send('/${id.name}/vol', [value.clamp(0, 127)]);

  @override
  void setPlaying(bool playing) => _send('/band/play', [playing ? 1 : 0]);

  /// The Max tempo slider is 0..80 and the clock adds 60, so 60..140 BPM.
  @override
  void setTempo(int bpm) => _send('/band/tempo', [bpm.clamp(60, 140) - 60]);

  /// 0..6 = C D E F G A B, the `key` umenu index.
  @override
  void setKey(int index) => _send('/band/key', [index.clamp(0, 6)]);

  @override
  void setScale(ScaleId scale) => _send('/band/scale', [scale.index]);

  @override
  void setReverb(int value) => _send('/band/reverb', [value.clamp(0, 127)]);

  /// `/band/volume` is the patch's `master` slider.
  @override
  void setMaster(int value) => _send('/band/volume', [value.clamp(0, 127)]);

  @override
  void setMetronome(bool on) => _send('/band/metro', [on ? 1 : 0]);
}

/// Exposed for tests that want the raw bytes of a hello.
Uint8List helloBytes(String ip) => OscMessage('/band/hello', [ip]).encode();
