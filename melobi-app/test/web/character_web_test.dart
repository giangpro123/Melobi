// On the web, freeing an ImageShader also frees its picture. Players share
// their pictures, so one leaving the screen must not break the others.
//   flutter test --platform chrome test/web
@TestOn('browser')
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/ui/character/animated_character.dart';
import 'package:melobi/ui/character/character_sprites.dart';

void main() {
  testWidgets('a player can leave and come back', (tester) async {
    late CharacterSprites sprites;
    await tester.runAsync(() async {
      Future<ui.Image> picture() {
        final r = ui.PictureRecorder();
        Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 8, 8), Paint());
        return r.endRecording().toImage(8, 8);
      }

      sprites = CharacterSprites(
        rest: await picture(),
        strike: await picture(),
        followThrough: await picture(),
      );
    });
    Widget stage(List<int> players, {bool still = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            for (final k in players)
              SizedBox(
                key: ValueKey(k),
                width: 100,
                child: AnimatedCharacter(id: 'bau', sprites: sprites),
              ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(stage([1, 2]));
    await tester.pumpWidget(stage([2])); // one leaves
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(stage([2, 3])); // and comes back
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(stage([2, 3], still: true));
    await tester.pumpWidget(stage([2, 3]));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(sprites.rest.debugDisposed, isFalse);
  });
}
