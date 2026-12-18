import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/app/app.dart';
import 'package:melobi/app/settings/settings_store.dart';
import 'package:melobi/core/backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SettingsStore> pump(
  WidgetTester tester, [
  Map<String, Object> initial = const {},
]) async {
  SharedPreferences.setMockInitialValues({'story.finished': true, ...initial});
  final store = await SettingsStore.load();
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  calmMotion(tester);
  await tester.pumpWidget(MelobiApp(settings: store));
  await tester.pumpAndSettle();
  return store;
}

/// Characters and the mascot animate forever; reduced motion stops them so
/// pumpAndSettle can settle.
void calmMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open-settings')));
  await tester.pumpAndSettle();
}

Future<void> typePin(WidgetTester tester, String pin) async {
  for (final d in pin.split('')) {
    await tester.tap(find.byKey(Key('pin-key-$d')));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> goBack(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await tester.pumpAndSettle();
}

Future<void> holdGate(WidgetTester tester) async {
  final g = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('hold-ring'))),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 3100));
  await g.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('defaults to Vietnamese and switches to English, persisted', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final store = await pump(tester);
    // The stage shows no words; its name lives in the semantics.
    expect(find.bySemanticsLabel('Sân khấu'), findsOneWidget);
    await openSettings(tester);
    await tester.tap(find.byKey(const Key('lang-en')));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    expect(store.language, 'en');
    // Instrument names stay Vietnamese.
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Stage'), findsOneWidget);
    expect(find.bySemanticsLabel('Đàn bầu'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('short hold does not open the PIN gate', (tester) async {
    await pump(tester);
    await openSettings(tester);
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('hold-ring'))),
    );
    await tester.pump(const Duration(seconds: 1));
    await g.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pin-key-1')), findsNothing);
  });

  testWidgets('first use creates a PIN, then wrong and right PIN', (
    tester,
  ) async {
    final store = await pump(tester);
    await openSettings(tester);
    await holdGate(tester);
    expect(store.hasPin, isFalse);
    await typePin(tester, '1234'); // create
    await typePin(tester, '1111'); // confirm mismatch
    expect(find.byKey(const Key('pin-error')), findsOneWidget);
    expect(store.hasPin, isFalse);
    await typePin(tester, '1234');
    await typePin(tester, '1234');
    expect(store.hasPin, isTrue);
    expect(find.text('Chế độ người lớn'), findsWidgets);
    expect(find.byKey(const Key('adult-tempo')), findsOneWidget);

    await goBack(tester);
    await tester.pumpAndSettle();
    await holdGate(tester);
    await typePin(tester, '9999');
    expect(find.text('Mã PIN chưa đúng'), findsOneWidget);
    await typePin(tester, '1234');
    expect(find.byKey(const Key('adult-tempo')), findsOneWidget);
  });

  testWidgets('adult controls write to the store', (tester) async {
    SharedPreferences.setMockInitialValues({'story.finished': true});
    final store = await SettingsStore.load();
    await store.setPin('4321');
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(MelobiApp(settings: store));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await holdGate(tester);
    await typePin(tester, '4321');
    await tester.drag(
      find.byKey(const Key('adult-tempo')),
      const Offset(200, 0),
    );
    await tester.pump();
    expect(store.tempo, isNot(SettingsStore.tempoDefault));
    await tester.scrollUntilVisible(
      find.byKey(const Key('adult-host')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.byKey(const Key('adult-host')),
      ' 192.168.1.5 ',
    );
    expect(store.maxHost, '', reason: 'saved on submit, not per keystroke');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(store.maxHost, '192.168.1.5');
  });

  testWidgets('free scale and seen hints persist per instrument', (
    tester,
  ) async {
    final store = await pump(tester);
    await tester.tap(find.byKey(const Key('player-bau')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gesture-hint')), findsOneWidget);
    expect(store.hintSeen(InstrumentId.bau), isTrue);
    expect(store.hintSeen(InstrumentId.sao), isFalse);
    await tester.tap(find.byKey(const Key('free-scale')));
    await tester.pumpAndSettle();
    expect(store.freeScale(InstrumentId.bau), isTrue);
    expect(store.freeScale(InstrumentId.sao), isFalse);
    await goBack(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-bau')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gesture-hint')), findsNothing);
  });

  test('settings persist across loads; PIN is hashed', () async {
    SharedPreferences.setMockInitialValues({'story.finished': true});
    var s = await SettingsStore.load();
    await s.setLanguage('en');
    await s.setTempo(120);
    await s.setScale(ScaleId.nam);
    await s.setKey(5);
    await s.setReverb(10);
    await s.setMaster(90);
    await s.setPin('2468');
    s = await SettingsStore.load();
    expect(s.language, 'en');
    expect(s.tempo, 120);
    expect(s.scale, ScaleId.nam);
    expect(s.key, 5);
    expect(s.reverb, 10);
    expect(s.master, 90);
    expect(s.verifyPin('2468'), isTrue);
    expect(s.verifyPin('0000'), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys().any((k) => prefs.get(k).toString().contains('2468')),
      isFalse,
    );
  });
}
