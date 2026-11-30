import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox_ui/testing.dart';

/// Every test of this package runs with the real fonts, loaded once before the first test (goldens draw letters,
/// text measures like on a phone).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadSbFonts();
  await testMain();
}
