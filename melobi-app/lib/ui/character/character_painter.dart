import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'character_motion.dart';
import 'character_sprites.dart';

/// Draws a sprite as an N x N mesh and deforms it from a [CharacterFrame].
///
/// The feet (bottom centre of the image) stay put while the body squashes,
/// stretches and sways above them. One `drawVertices` call per frame.
class CharacterPainter extends CustomPainter {
  CharacterPainter({
    required this.sprites,
    required this.frameOf,
    required Listenable repaint,
    this.warp = true,
  }) : super(repaint: repaint) {
    _shaders = {
      CharacterPose.rest: _shader(sprites.rest),
      CharacterPose.strike: _shader(sprites.strike),
      CharacterPose.followThrough: _shader(sprites.followThrough),
    };
    final w = sprites.rest.width.toDouble();
    final h = sprites.rest.height.toDouble();
    var k = 0;
    for (var j = 0; j <= grid; j++) {
      for (var i = 0; i <= grid; i++) {
        _tex[k++] = w * i / grid;
        _tex[k++] = h * j / grid;
      }
    }
    var q = 0;
    for (var j = 0; j < grid; j++) {
      for (var i = 0; i < grid; i++) {
        final a = j * (grid + 1) + i;
        final b = a + 1;
        final c = a + grid + 1;
        final d = c + 1;
        _idx[q++] = a;
        _idx[q++] = b;
        _idx[q++] = c;
        _idx[q++] = b;
        _idx[q++] = d;
        _idx[q++] = c;
      }
    }
  }

  static const int grid = 8;
  static const double headroom = 0.94;

  final CharacterSprites sprites;
  final CharacterFrame Function() frameOf;
  final bool warp;

  late final Map<CharacterPose, ui.ImageShader> _shaders;
  final Float32List _pos = Float32List((grid + 1) * (grid + 1) * 2);
  final Float32List _tex = Float32List((grid + 1) * (grid + 1) * 2);
  final Uint16List _idx = Uint16List(grid * grid * 6);
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  static ui.ImageShader _shader(ui.Image image) => ui.ImageShader(
    image,
    TileMode.clamp,
    TileMode.clamp,
    Matrix4.identity().storage,
    filterQuality: FilterQuality.medium,
  );

  /// Where the undeformed image lands: bottom-centre aligned, contained,
  /// leaving a little headroom for the hop.
  Rect fit(Size size) {
    final aspect = sprites.aspect;
    // Size every player as if it were as wide as the widest one (đàn tranh,
    // 567x720), so narrow players like sáo trúc aren't drawn taller.
    const widestAspect = 567 / 720;
    final h = math.min(size.height * headroom, size.width / widestAspect);
    final w = h * aspect;
    return Rect.fromLTWH((size.width - w) / 2, size.height - h, w, h);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final f = frameOf();
    final r = fit(size);
    final paint = _paint..shader = _shaders[f.pose];

    if (!warp) {
      final src = Rect.fromLTWH(
        0,
        0,
        sprites.rest.width.toDouble(),
        sprites.rest.height.toDouble(),
      );
      final img = switch (f.pose) {
        CharacterPose.rest => sprites.rest,
        CharacterPose.strike => sprites.strike,
        CharacterPose.followThrough => sprites.followThrough,
      };
      canvas.drawImageRect(img, src, r, Paint()..filterQuality = FilterQuality.medium);
      return;
    }

    final cx = r.center.dx;
    final bottom = r.bottom;
    final sy = 1 - 0.035 * f.squash + 0.008 * f.breathe + 0.01 * f.bob;
    final sxBase = 1 + 0.022 * f.squash - 0.004 * f.breathe;
    final lift = f.bob * 0.03 * r.height;
    final swayPx = (0.006 * f.sway + 0.012 * f.lean) * r.width;

    var k = 0;
    for (var j = 0; j <= grid; j++) {
      final v = j / grid;
      final hg = 1 - v; // 0 at the feet, 1 at the head
      final sx = sxBase + 0.008 * f.squash * math.sin(math.pi * v);
      final y = bottom + (r.top + v * r.height - bottom) * sy - lift;
      final shift = swayPx * hg * hg;
      for (var i = 0; i <= grid; i++) {
        final x = cx + (r.left + r.width * i / grid - cx) * sx + shift;
        _pos[k++] = x;
        _pos[k++] = y;
      }
    }

    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _pos,
      textureCoordinates: _tex,
      indices: _idx,
    );
    canvas.drawVertices(vertices, BlendMode.srcOver, paint);
    vertices.dispose();
  }

  void dispose() {
    // In the browser a disposed shader also frees the shared sprite image,
    // so another card showing the same player would go blank.
    if (kIsWeb) return;
    for (final s in _shaders.values) {
      s.dispose();
    }
  }

  @override
  bool shouldRepaint(CharacterPainter old) =>
      old.sprites != sprites || old.warp != warp;
}
