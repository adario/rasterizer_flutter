import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs each test file's tests with an empty [rootBundle] cache.
///
/// Both flame_vector_rasterizer and flame_svg read SVGs as strings, which
/// [rootBundle] caches as futures shared by all of a file's tests. A load that
/// one test left running, in its fake time, would never complete in the next
/// test, whose game would then never load.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(rootBundle.clear);
  await testMain();
}
