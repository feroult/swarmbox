import '../domain/quick_action.dart';
import 'quick_actions_driver_io.dart' if (dart.library.js_interop) 'quick_actions_driver_web.dart' as platform;

/// Callback invoked when the person launches or resumes the app from a home screen icon shortcut.
typedef QuickActionCallback = void Function(String type);

/// Platform driver for app icon quick actions (`quick_actions` on iOS/Android, no-op on web and desktop).
abstract interface class QuickActionsDriver {
  Future<void> initialize(QuickActionCallback onAction);
  Future<void> setShortcutItems(List<QuickActionShortcut> items);
}

/// Creates the real [QuickActionsDriver] for the current platform.
QuickActionsDriver createQuickActionsDriver() => platform.createPlatformQuickActionsDriver();
