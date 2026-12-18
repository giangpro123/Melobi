import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/ui/character/character_sprites.dart';
import 'package:melobi/ui/dev/character_gallery.dart';

void main() {
  testWidgets('all six players decode from the bundled WebP, poses aligned', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final id in CharacterSprites.ids) {
        final s = await CharacterSprites.load(id);
        expect(s.strike.width, s.rest.width, reason: id);
        expect(s.strike.height, s.rest.height, reason: id);
        expect(s.followThrough.width, s.rest.width, reason: id);
        expect(s.followThrough.height, s.rest.height, reason: id);
        expect(s.rest.width <= 512 && s.rest.height <= 512, isTrue);
      }
    });
  });

  testWidgets('gallery builds and a note button works', (tester) async {
    await tester.runAsync(() => CharacterSprites.preload());
    await tester.pumpWidget(const MaterialApp(home: CharacterGallery()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Note bau'), findsOneWidget);
    await tester.tap(find.text('Note bau'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
  });
}
