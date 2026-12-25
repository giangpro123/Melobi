import 'dart:async';

import 'golden_tolerance_stub.dart'
    if (dart.library.io) 'golden_tolerance_io.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  allowSmallGoldenDifferences();
  await testMain();
}
