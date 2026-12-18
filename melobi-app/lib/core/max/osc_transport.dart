library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// One received UDP datagram.
class OscDatagram {
  const OscDatagram(this.data, this.from, this.fromPort);
  final Uint8List data;
  final InternetAddress from;
  final int fromPort;
}

/// The socket seam, so [MaxBackend] can be tested without a network.
abstract interface class OscTransport {
  /// Bind and start delivering [datagrams].
  Future<void> bind();

  /// The local port actually bound (useful when asked for port 0).
  int get port;

  Stream<OscDatagram> get datagrams;

  void send(Uint8List data, InternetAddress to, int port);

  Future<void> close();
}

/// `dart:io` UDP. Listens on [listenPort] (7401 for the patch's beacon) and
/// sends from the same socket, with broadcast allowed.
class UdpOscTransport implements OscTransport {
  UdpOscTransport({
    this.listenPort = 7401,
    InternetAddress? bindAddress,
  }) : bindAddress = bindAddress ?? InternetAddress.anyIPv4;

  final int listenPort;
  final InternetAddress bindAddress;

  RawDatagramSocket? _socket;
  final _controller = StreamController<OscDatagram>.broadcast();
  StreamSubscription<RawSocketEvent>? _sub;

  @override
  int get port => _socket?.port ?? 0;

  @override
  Stream<OscDatagram> get datagrams => _controller.stream;

  @override
  Future<void> bind() async {
    if (_socket != null) return;
    final s = await RawDatagramSocket.bind(
      bindAddress,
      listenPort,
      reuseAddress: true,
    );
    s.broadcastEnabled = true;
    _socket = s;
    _sub = s.listen((e) {
      if (e != RawSocketEvent.read) return;
      Datagram? d;
      while ((d = s.receive()) != null) {
        _controller.add(OscDatagram(d!.data, d.address, d.port));
      }
    });
  }

  @override
  void send(Uint8List data, InternetAddress to, int port) {
    try {
      _socket?.send(data, to, port);
    } on SocketException {
      // Network unreachable (wifi off, etc). The connection watchdog reports it.
    }
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    _socket?.close();
    _socket = null;
    await _controller.close();
  }
}
