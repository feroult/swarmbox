import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/application/box_settings.dart';
import '../../settings/domain/box_settings_info.dart';
import '../data/mic_settings.dart';

/// The language the box's agents (and its Whisper) speak (M32's box setting), shown as a small label while
/// recording; null where the box does not say (no `box.settings`, or not read yet).
final speechLanguageProvider = Provider<BoxLanguage?>((ref) => ref.watch(boxSettingsProvider).value?.agentLanguage);

/// Opens the phone's settings for this app, where a refused microphone is allowed again; null where there are none
/// (the web: the browser's site settings, which the words say instead).
final openMicSettingsProvider = Provider<Future<void> Function()?>((ref) {
  const settings = MicSettings();
  return settings.available ? settings.open : null;
});
