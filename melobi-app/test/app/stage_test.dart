import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/app/app.dart';
import 'package:melobi/app/settings/settings_store.dart';
import 'package:melobi/core/backend.dart';
import 'package:melobi/ui/stage/stage_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pump(WidgetTester tester, Size size) async {
    SharedPreferences.setMockInitialValues({'story.finished': true});
    final store = await SettingsStore.load();
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(MelobiApp(settings: store));
    await tester.pumpAndSettle();
  }

  double stageLine(WidgetTester tester) =>
      StageLayout(tester.view.physicalSize / 2).stageHeight;

  for (final size in const [Size(1280, 800), Size(844, 390), Size(1024, 768)]) {
    testWidgets('every waiting player can be dragged onto the stage, $size',
        (tester) async {
      await pump(tester, size);
      for (final id in InstrumentId.values) {
        if (id == InstrumentId.bau || id == InstrumentId.tranh) continue;
        final from = tester.getCenter(find.byKey(Key('player-${id.name}')));
        expect(from.dy, greaterThan(stageLine(tester)), reason: '$id waits');
        await tester.dragFrom(from, Offset(0, -(from.dy - size.height * 0.3)));
        await tester.pumpAndSettle();
        final now = tester.getCenter(find.byKey(Key('player-${id.name}')));
        expect(now.dy, lessThan(stageLine(tester)), reason: '$id on stage');
      }
      // And one back down again.
      final on = tester.getCenter(find.byKey(const Key('player-gong')));
      await tester.dragFrom(on, Offset(0, size.height * 0.9 - on.dy));
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.byKey(const Key('player-gong'))).dy,
          greaterThan(stageLine(tester)));
    });
  }

  testWidgets('Melobi greets, and talks when touched', (tester) async {
    await pump(tester, const Size(1280, 800));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Chào bạn nhỏ!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300)); // fade out
    expect(find.text('Chào bạn nhỏ!'), findsNothing);
    await tester.tap(find.byKey(const Key('mascot')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Chào bạn nhỏ!'), findsOneWidget);
    await tester.tap(find.byKey(const Key('mascot')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Kéo bạn lên sân khấu nhé!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('on an instrument the player offers help, and shows where',
      (tester) async {
    await pump(tester, const Size(1280, 800));
    await tester.tap(find.byKey(const Key('player-bau')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Bạn có cần giúp không?'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byKey(const Key('player-help')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Chạm vào chỗ màu vàng nhé!'), findsOneWidget);
    expect(find.byKey(const Key('gesture-hint')), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('the card shows the fact and region, and plays a few notes',
      (tester) async {
    await pump(tester, const Size(1280, 800));
    await tester.tap(find.byKey(const Key('player-gong')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-card')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cồng chiêng bằng đồng'), findsOneWidget);
    expect(find.text('Tây Nguyên'), findsOneWidget);
    await tester.tap(find.byKey(const Key('card-listen')));
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byKey(const Key('card-read')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-card')), findsOneWidget);
  });

  for (final size in const [Size(844, 390), Size(1024, 768)]) {
    testWidgets('instrument and card screens lay out without overflow, $size',
        (tester) async {
      await pump(tester, size);
      for (final id in InstrumentId.values) {
        await tester.tap(find.byKey(Key('player-${id.name}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open-card')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('back')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('back')));
        await tester.pumpAndSettle();
      }
    });
  }
}
