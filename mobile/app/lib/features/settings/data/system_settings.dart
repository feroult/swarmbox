import 'package:app_settings/app_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The phone's own settings, where it chooses an app's language: iOS (Settings › SwarmBox › Language, offered from
/// `CFBundleLocalizations`) and Android 13+ (App languages, offered from `locales_config.xml`).
class SystemSettings {
  const SystemSettings();

  static const _system = MethodChannel('dev.swarmbox.app/system');

  /// Android's API level (MainActivity answers it), or null elsewhere or when it cannot say.
  Future<int?> androidSdk() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await _system.invokeMethod<int>('sdkInt');
    } on Object {
      return null;
    }
  }

  /// Opens the system's page for this app's language: Android's App languages, or the app's page in iOS Settings.
  Future<void> openAppLanguage() => AppSettings.openAppSettings(
    type: defaultTargetPlatform == TargetPlatform.android ? AppSettingsType.appLocale : AppSettingsType.settings,
  );
}
