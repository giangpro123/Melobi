/// A small OSC 1.0 codec: int32, float32, string and blob arguments, plus
/// bundles on decode. Enough for the Max patch, with no dependency.
library;

import 'dart:convert';
import 'dart:typed_data';

class OscFormatException implements Exception {
  const OscFormatException(this.message);
  final String message;
  @override
  String toString() => 'OscFormatException: $message';
}

/// One OSC message. Arguments are [int] (int32), [double] (float32),
/// [String] or [Uint8List] (blob).
class OscMessage {
  const OscMessage(this.address, [this.args = const []]);

  final String address;
  final List<Object> args;

  String get typeTags {
    final b = StringBuffer(',');
    for (final a in args) {
      b.write(switch (a) {
        int() => 'i',
        double() => 'f',
        String() => 's',
        Uint8List() => 'b',
        _ => throw ArgumentError('Unsupported OSC argument: $a'),
      });
    }
    return b.toString();
  }

  Uint8List encode() {
    final out = BytesBuilder(copy: false);
    _writeString(out, address);
    _writeString(out, typeTags);
    for (final a in args) {
      switch (a) {
        case int():
          final d = ByteData(4)..setInt32(0, a, Endian.big);
          out.add(d.buffer.asUint8List());
        case double():
          final d = ByteData(4)..setFloat32(0, a, Endian.big);
          out.add(d.buffer.asUint8List());
        case String():
          _writeString(out, a);
        case Uint8List():
          final d = ByteData(4)..setInt32(0, a.length, Endian.big);
          out.add(d.buffer.asUint8List());
          out.add(a);
          out.add(Uint8List((4 - a.length % 4) % 4));
        default:
          throw ArgumentError('Unsupported OSC argument: $a');
      }
    }
    return out.takeBytes();
  }

  /// Decodes one message, not a bundle (see [decodeOscPacket]).
  static OscMessage decode(Uint8List bytes) {
    final r = _Reader(bytes);
    final address = r.string();
    if (!address.startsWith('/')) {
      throw OscFormatException('address must start with "/": $address');
    }
    // Very old senders omit the type tag string.
    if (r.atEnd) return OscMessage(address);
    final tags = r.string();
    if (!tags.startsWith(',')) {
      throw OscFormatException('missing type tags: $tags');
    }
    final args = <Object>[];
    for (var i = 1; i < tags.length; i++) {
      switch (tags[i]) {
        case 'i':
          args.add(r.int32());
        case 'f':
          args.add(r.float32());
        case 's' || 'S':
          args.add(r.string());
        case 'b':
          args.add(r.blob());
        case 'h':
          args.add(r.int64());
        case 'd':
          args.add(r.float64());
        case 'c':
          args.add(String.fromCharCode(r.int32()));
        case 'r' || 'm':
          args.add(r.int32());
        case 't':
          args.add(r.int64());
        case 'T':
          args.add(1);
        case 'F':
          args.add(0);
        case 'N' || 'I':
          break;
        default:
          throw OscFormatException('unknown type tag "${tags[i]}"');
      }
    }
    return OscMessage(address, args);
  }

  @override
  bool operator ==(Object other) =>
      other is OscMessage &&
      other.address == address &&
      _listEq(other.args, args);

  @override
  int get hashCode => Object.hash(address, Object.hashAll(args));

  @override
  String toString() => 'OscMessage($address, $args)';
}

/// Decodes a datagram that holds a message or a (nested) bundle into a flat
/// list of messages. Malformed content throws [OscFormatException].
List<OscMessage> decodeOscPacket(Uint8List bytes) {
  if (bytes.isEmpty) throw const OscFormatException('empty packet');
  if (bytes[0] != 0x23 /* '#' */) return [OscMessage.decode(bytes)];
  final r = _Reader(bytes);
  if (r.string() != '#bundle') {
    throw const OscFormatException('bad bundle header');
  }
  r.int64(); // time tag, ignored: Max delivers immediately
  final out = <OscMessage>[];
  while (!r.atEnd) {
    final size = r.int32();
    if (size < 0 || size > r.remaining) {
      throw const OscFormatException('bad bundle element size');
    }
    out.addAll(decodeOscPacket(r.bytes(size)));
  }
  return out;
}

void _writeString(BytesBuilder out, String s) {
  final b = utf8.encode(s);
  out.add(b);
  out.add(Uint8List(4 - b.length % 4)); // at least one NUL, padded to 4
}

bool _listEq(List<Object> a, List<Object> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i], y = b[i];
    if (x is Uint8List && y is Uint8List) {
      if (!_listEq(x.toList(), y.toList())) return false;
    } else if (x != y) {
      return false;
    }
  }
  return true;
}

class _Reader {
  _Reader(this._data) : _view = ByteData.sublistView(_data);
  final Uint8List _data;
  final ByteData _view;
  int _pos = 0;

  bool get atEnd => _pos >= _data.length;
  int get remaining => _data.length - _pos;

  void _need(int n) {
    if (n < 0 || _pos + n > _data.length) {
      throw const OscFormatException('truncated packet');
    }
  }

  int int32() {
    _need(4);
    final v = _view.getInt32(_pos, Endian.big);
    _pos += 4;
    return v;
  }

  int int64() {
    _need(8);
    final v = _view.getInt64(_pos, Endian.big);
    _pos += 8;
    return v;
  }

  double float32() {
    _need(4);
    final v = _view.getFloat32(_pos, Endian.big);
    _pos += 4;
    return v;
  }

  double float64() {
    _need(8);
    final v = _view.getFloat64(_pos, Endian.big);
    _pos += 8;
    return v;
  }

  String string() {
    var end = _pos;
    while (end < _data.length && _data[end] != 0) {
      end++;
    }
    if (end >= _data.length) {
      throw const OscFormatException('unterminated string');
    }
    final s = utf8.decode(_data.sublist(_pos, end), allowMalformed: true);
    _pos += (end - _pos) + 4 - (end - _pos) % 4;
    if (_pos > _data.length) {
      throw const OscFormatException('string padding is truncated');
    }
    return s;
  }

  Uint8List blob() {
    final n = int32();
    _need(n);
    final b = Uint8List.fromList(_data.sublist(_pos, _pos + n));
    _pos += n + (4 - n % 4) % 4;
    if (_pos > _data.length) _pos = _data.length;
    return b;
  }

  Uint8List bytes(int n) {
    _need(n);
    final b = Uint8List.sublistView(_data, _pos, _pos + n);
    _pos += n;
    return b;
  }
}
