import 'dart:io';

import 'package:flutter/services.dart';

/// Instrument id, display name, and a note inside its range.
const instruments = [
  ('bau', 'Đàn bầu', 76),
  ('tranh', 'Đàn tranh', 60),
  ('sao', 'Sáo trúc', 76),
  ('trung', "Đàn t'rưng", 67),
  ('trong', 'Trống cơm', 36),
  ('gong', 'Cồng chiêng', 48),
];

/// sfizz reads real files, so bundled assets are copied out of the app first.
Future<String> unpackInstruments() async {
  const root = 'assets/instruments';
  final out = Directory('${Directory.systemTemp.path}/melobi_instruments');
  final list = await rootBundle.loadString('$root/files.txt');
  for (final name in list.trim().split('\n')) {
    final file = File('${out.path}/$name');
    final data = await rootBundle.load('$root/$name');
    if (file.existsSync() && file.lengthSync() == data.lengthInBytes) continue;
    await file.create(recursive: true);
    await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  }
  return out.path;
}
