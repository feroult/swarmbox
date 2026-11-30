/// For tests of `swarmbox_ui` and of the app: `flutter test` does not load the bundled fonts by itself, so a golden
/// would draw boxes instead of letters (R10 of 08-roadmap).
library;

import 'package:flutter/services.dart';

const _fonts = {
  'Inter': ['Inter-Regular', 'Inter-Medium', 'Inter-SemiBold', 'Inter-Bold'],
  'JetBrains Mono': ['JetBrainsMono-Regular', 'JetBrainsMono-SemiBold', 'JetBrainsMono-Bold'],
};

bool _loaded = false;

/// Loads Inter and JetBrains Mono as the themes name them (`packages/swarmbox_ui/<family>`). Once per test run.
Future<void> loadSbFonts() async {
  if (_loaded) return;
  for (final MapEntry(key: family, value: files) in _fonts.entries) {
    final loader = FontLoader('packages/swarmbox_ui/$family');
    for (final f in files) {
      loader.addFont(rootBundle.load('packages/swarmbox_ui/fonts/$f.ttf'));
    }
    await loader.load();
  }
  _loaded = true;
}
