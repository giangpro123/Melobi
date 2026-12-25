import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Linux (GitHub) and macOS smooth edges slightly differently, so up to 0.5%
/// of the pixels may differ from a golden image.
void allowSmallGoldenDifferences() {
  final current = goldenFileComparator;
  if (current is LocalFileComparator) {
    goldenFileComparator = _Tolerant(current.basedir.resolve('any_test.dart'));
  }
}

class _Tolerant extends LocalFileComparator {
  _Tolerant(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= 0.005) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}
