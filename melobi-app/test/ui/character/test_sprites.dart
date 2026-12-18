import 'dart:ui' as ui;

import 'package:melobi/ui/character/character_sprites.dart';

/// Three solid, differently coloured 60x100 images, so poses are visible.
Future<CharacterSprites> makeTestSprites() async {
  Future<ui.Image> solid(ui.Color c) async {
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 60, 100),
      ui.Paint()..color = c,
    );
    canvas.drawRect(
      const ui.Rect.fromLTWH(20, 10, 20, 20),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    return rec.endRecording().toImage(60, 100);
  }

  return CharacterSprites(
    rest: await solid(const ui.Color(0xFF3366CC)),
    strike: await solid(const ui.Color(0xFFCC3333)),
    followThrough: await solid(const ui.Color(0xFF33AA55)),
  );
}
