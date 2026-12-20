import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/ui/character/animated_character.dart';
import 'package:melobi/ui/character/character_motion.dart';
import 'package:melobi/ui/character/character_sprites.dart';

import 'test_sprites.dart';

Widget host(Widget child, {bool reduced = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Scaffold(body: Center(child: SizedBox(width: 200, height: 300, child: child))),
  ),
);

void main() {
  late CharacterSprites sprites;

  setUp(() async {
    sprites = await makeTestSprites();
  });

  testWidgets('renders and runs one ticker', (tester) async {
    await tester.pumpWidget(host(AnimatedCharacter(id: 'bau', sprites: sprites)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CustomPaint), findsWidgets);
    final st = tester.state<AnimatedCharacterState>(find.byType(AnimatedCharacter));
    expect(st.debugTickerActive, isTrue);
    expect(st.debugPose, CharacterPose.rest);
  });

  testWidgets('reacts to notes from controller and stream', (tester) async {
    final ctl = CharacterController();
    final stream = StreamController<void>.broadcast(sync: true);
    final steps = StreamController<int>.broadcast(sync: true);
    addTearDown(() {
      ctl.dispose();
      stream.close();
      steps.close();
    });
    await tester.pumpWidget(host(AnimatedCharacter(
      id: 'sao',
      sprites: sprites,
      controller: ctl,
      notes: stream.stream,
      steps: steps.stream,
    )));
    final st = tester.state<AnimatedCharacterState>(find.byType(AnimatedCharacter));
    await tester.pump(const Duration(milliseconds: 500));
    steps.add(0);
    ctl.note();
    await tester.pump(const Duration(milliseconds: 30));
    expect(st.debugPose, CharacterPose.strike);
    await tester.pump(const Duration(milliseconds: 120));
    expect(st.debugPose, CharacterPose.followThrough);
    await tester.pump(const Duration(milliseconds: 300));
    expect(st.debugPose, CharacterPose.rest);
    stream.add(null);
    await tester.pump(const Duration(milliseconds: 20));
    expect(st.debugPose, CharacterPose.strike);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('reduced motion: no ticker, pose swap only', (tester) async {
    final ctl = CharacterController();
    addTearDown(ctl.dispose);
    await tester.pumpWidget(host(
      AnimatedCharacter(id: 'gong', sprites: sprites, controller: ctl),
      reduced: true,
    ));
    final st = tester.state<AnimatedCharacterState>(find.byType(AnimatedCharacter));
    expect(st.debugTickerActive, isFalse);
    ctl.note();
    expect(st.debugPose, CharacterPose.strike);
    await tester.pump(const Duration(milliseconds: 150));
    expect(st.debugPose, CharacterPose.followThrough);
    await tester.pump(const Duration(milliseconds: 200));
    expect(st.debugPose, CharacterPose.rest);
    expect(st.debugTickerActive, isFalse);
  });

  testWidgets('disposes cleanly with pending pose timers', (tester) async {
    final ctl = CharacterController();
    addTearDown(ctl.dispose);
    await tester.pumpWidget(host(
      AnimatedCharacter(id: 'trong', sprites: sprites, controller: ctl),
      reduced: true,
    ));
    ctl.note();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('golden: reduced-motion rest frame', (tester) async {
    await tester.pumpWidget(RepaintBoundary(
      key: const Key('shot'),
      child: host(AnimatedCharacter(id: 'bau', sprites: sprites), reduced: true),
    ));
    await tester.pump();
    await expectLater(
      find.byKey(const Key('shot')),
      matchesGoldenFile('goldens/rest_reduced.png'),
    );
  });
}
