import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/app/app.dart';
import 'package:melobi/app/backend/backend_controller.dart';
import 'package:melobi/app/settings/settings_store.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/core/lesson/segment.dart';
import 'package:melobi/core/local_backend.dart';
import 'package:melobi/ui/instruments/instrument_surface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../music/fakes.dart';

/// The guided story: help a musician, they join the band.
void main() {
  late SettingsStore settings;
  late LocalBackend local;
  late BackendController controller;

  Future<void> pump(
    WidgetTester tester, [
    Map<String, Object> prefs = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(prefs);
    settings = await SettingsStore.load();
    local = LocalBackend(
      sink: FakeSink(),
      scheduler: FakeScheduler(),
      loopLoader: (id) async =>
          File('assets/loops/${id.name}.loops.txt').readAsString(),
    );
    controller = BackendController(settings: settings, local: local);
    await tester.runAsync(controller.start);
    tester.view.physicalSize = const Size(2560, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(MelobiApp(settings: settings, backend: controller));
    await tester.pumpAndSettle();
  }

  /// Touches every lit spot of [id]'s part, in order.
  Future<void> playPart(
    WidgetTester tester,
    InstrumentId id, {
    int wrong = 0,
  }) async {
    final table = local.engine.engine(id).looper.table;
    final seg = Segment.fromLoops(id, table);
    final surface = InstrumentSurface.of(id);
    Future<void> hit(int mark) async {
      final c = surface.toCanonical(surface.marks[mark])!;
      local.touch(id, TouchPoint(0, TouchPhase.down, c.dx, c.dy));
      await tester.pump();
      local.touch(id, TouchPoint(0, TouchPhase.up, c.dx, c.dy));
      await tester.pump();
    }

    for (var i = 0; i < wrong; i++) {
      // A spot that is not the first one wanted.
      final first = seg.beats.first.marks.first;
      await hit(first == 0 ? surface.marks.length - 1 : 0);
    }
    for (final b in seg.beats) {
      for (final m in b.marks) {
        await hit(m);
      }
    }
  }

  /// The lesson screen animates its spots all the time: step time instead
  /// of waiting to settle.
  Future<void> wait(WidgetTester tester, [int ms = 1000]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the story starts with everyone in the roster', (tester) async {
    await pump(tester);
    expect(controller.onStage, isEmpty);
    expect(find.byKey(const Key('pattern-trong')), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    // Melobi asks for the drummer first.
    expect(find.textContaining('trống cơm'), findsWidgets);
  });

  testWidgets('helping the drummer: lesson, stars, and up to the stage', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('player-trong')));
    await wait(tester);
    expect(find.byKey(const Key('lesson-melobi')), findsOneWidget);
    expect(find.byKey(const Key('free-scale')), findsNothing);

    await playPart(tester, InstrumentId.trong, wrong: 1);
    await wait(tester);
    // Round 1 done with one mistake: two stars and the choice.
    expect(find.byKey(const Key('lesson-in-time')), findsOneWidget);
    await tester.tap(find.byKey(const Key('lesson-to-stage')));
    await wait(tester, 3400);
    await wait(tester);

    expect(settings.storyStars(InstrumentId.trong), 2);
    expect(controller.onStage, {InstrumentId.trong});
    await tester.pump(const Duration(seconds: 2));
    expect(controller.playing, isTrue, reason: 'the song plays from the top');
    await tester.pump(const Duration(seconds: 9));
    expect(
      find.textContaining('cồng chiêng'),
      findsWidgets,
      reason: 'then Melobi asks for the next musician',
    );
    controller.setBandPlaying(false);
  });

  testWidgets('players cannot be dragged during the story', (tester) async {
    await pump(tester);
    final from = tester.getCenter(find.byKey(const Key('player-gong')));
    await tester.dragFrom(from, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(controller.onStage, isEmpty);
  });

  testWidgets('after the last musician: the concert, then free play', (
    tester,
  ) async {
    await pump(tester, {
      for (final id in InstrumentId.values)
        if (id != InstrumentId.sao) 'story.${id.name}': 3,
    });
    expect(controller.onStage.length, 5);
    await tester.tap(find.byKey(const Key('player-sao')));
    await wait(tester);
    await playPart(tester, InstrumentId.sao);
    await wait(tester);
    await tester.tap(find.byKey(const Key('lesson-to-stage')));
    await wait(tester, 3400);
    await wait(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.onStage.length, 6);
    expect(settings.storyFinished, isFalse);
    await tester.pump(const Duration(seconds: 17));
    expect(settings.storyFinished, isTrue);
    controller.setBandPlaying(false);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('settings can start the story again', (tester) async {
    await pump(tester, {'story.finished': true, 'story.bau': 3});
    expect(settings.storyFinished, isTrue);
    await settings.resetStory();
    expect(settings.storyFinished, isFalse);
    expect(settings.storyDoneSet, isEmpty);
  });
}
