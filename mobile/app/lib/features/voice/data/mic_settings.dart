import 'package:app_settings/app_settings.dart';
import 'package:flutter/foundation.dart';

/// The phone's own page for this app, where its microphone is allowed again (iOS Settings › SwarmBox, Android's App
/// info › Permissions). The web has none: the browser's site settings, which the words say.
class MicSettings {
  const MicSettings();

  /// Whether this platform has a page to open.
  bool get available => !kIsWeb;

  Future<void> open() => AppSettings.openAppSettings();
}
