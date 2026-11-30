import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox_ui/testing.dart';

/// The app's tests run with the real fonts, loaded once: text measures as on a phone, goldens draw letters.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadSbFonts();
  await testMain();
}
