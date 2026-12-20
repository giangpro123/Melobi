import 'dart:io';

import 'package:flutter/services.dart';

/// Progress of getting the instruments ready, for a splash screen.
class LoadProgress {
  const LoadProgress(this.stage, this.fraction);

  /// What is happening now.
  final LoadStage stage;

  /// 0..1 over the whole start-up.
  final double fraction;

  bool get done => stage == LoadStage.ready;

  @override
  String toString() => 'LoadProgress($stage, ${fraction.toStringAsFixed(2)})';
}

enum LoadStage { extracting, loading, ready }

/// sfizz reads real files, so the bundled instruments are copied to storage.
///
/// The bundle carries `version.txt`; the copy is redone only when it differs
/// from the marker left in [target] by the previous run.
class InstrumentAssets {
  InstrumentAssets({
    required this.target,
    AssetBundle? bundle,
    this.root = 'assets/instruments',
  }) : bundle = bundle ?? rootBundle;

  final Directory target;
  final AssetBundle bundle;
  final String root;

  static const _marker = '.version';

  /// Copies what is missing or out of date. Returns the folder holding the
  /// `.sfz` files. [onProgress] gets 0..1.
  Future<String> extract({void Function(double)? onProgress}) async {
    final version = (await bundle.loadString('$root/version.txt')).trim();
    final marker = File('${target.path}/$_marker');
    final names = (await bundle.loadString('$root/files.txt'))
        .trim()
        .split('\n')
        .where((n) => n.isNotEmpty)
        .toList();

    final current = marker.existsSync() && marker.readAsStringSync() == version;
    if (current && names.every((n) => File('${target.path}/$n').existsSync())) {
      onProgress?.call(1);
      return target.path;
    }

    // Marker goes first so a half-finished copy is redone next time.
    if (marker.existsSync()) marker.deleteSync();
    await target.create(recursive: true);
    for (var i = 0; i < names.length; i++) {
      final file = File('${target.path}/${names[i]}');
      final data = await bundle.load('$root/${names[i]}');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      onProgress?.call((i + 1) / names.length);
    }
    await marker.writeAsString(version);
    return target.path;
  }
}
