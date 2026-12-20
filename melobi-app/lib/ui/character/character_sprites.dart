import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// The three aligned images of one player (same crop box, so swapping poses
/// does not shift anything).
class CharacterSprites {
  const CharacterSprites({
    required this.rest,
    required this.strike,
    required this.followThrough,
  });

  final ui.Image rest;
  final ui.Image strike;
  final ui.Image followThrough;

  double get aspect => rest.width / rest.height;

  static const ids = ['bau', 'tranh', 'sao', 'trung', 'trong', 'gong'];

  static final Map<String, Future<CharacterSprites>> _cache = {};

  /// Decodes once per id and bundle; later calls share the same future.
  static Future<CharacterSprites> load(String id, {AssetBundle? bundle}) {
    final b = bundle ?? rootBundle;
    return _cache.putIfAbsent('${identityHashCode(b)}/$id', () async {
      final images = await Future.wait([
        _decode(b, 'assets/art/player_$id.webp'),
        _decode(b, 'assets/art/player_${id}_pose1.webp'),
        _decode(b, 'assets/art/player_${id}_pose2.webp'),
      ]);
      return CharacterSprites(
        rest: images[0],
        strike: images[1],
        followThrough: images[2],
      );
    });
  }

  /// Warm the cache, e.g. while a splash screen is up.
  static Future<void> preload({AssetBundle? bundle}) =>
      Future.wait(ids.map((i) => load(i, bundle: bundle)));

  static void clearCache() => _cache.clear();

  static Future<ui.Image> _decode(AssetBundle bundle, String key) async {
    final data = await bundle.load(key);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}
