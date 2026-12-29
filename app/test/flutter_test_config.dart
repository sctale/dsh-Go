// Runs around every test file under test/: real fonts first (strict: a
// missing font fails the run), so no test measures or draws the test
// engine's box font. No binding here: tests that never pump keep real
// sockets and HTTP.

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'support/test_defaults.dart';
import 'support/test_fonts.dart';

/// Golden baselines are rendered on Linux CI; Windows Skia antialiasing differs
/// on most screens. Skip pixel comparison on Windows unless explicitly asked
/// (`DSH_CHECK_GOLDENS=1`); golden files are still written by --update-goldens.
class _WindowsGoldenComparator extends GoldenFileComparator {
  _WindowsGoldenComparator(this._inner);

  final GoldenFileComparator _inner;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async =>
      Platform.environment['DSH_CHECK_GOLDENS'] == '1' ? _inner.compare(imageBytes, golden) : true;

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) => _inner.update(golden, imageBytes);

  @override
  Uri getTestUri(Uri key, int? version) => _inner.getTestUri(key, version);
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await loadTestFonts();
  // Also sets debugDesktop = false: the phone layout unless a test asks.
  applyTestDefaults();
  if (Platform.isWindows && goldenFileComparator is! _WindowsGoldenComparator) {
    goldenFileComparator = _WindowsGoldenComparator(goldenFileComparator);
  }
  await testMain();
}
