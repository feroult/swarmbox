import '../domain/notification_item.dart';
import 'notification_driver_io.dart' if (dart.library.js_interop) 'notification_driver_web.dart' as platform;

/// Callback invoked when the person taps a notification or one of its actions.
typedef NotificationActionHandler = void Function(NotificationActionEvent event);

/// Platform driver for local notifications: `flutter_local_notifications` on mobile, the browser Notification API on web.
abstract interface class NotificationDriver {
  /// Whether this driver runs in a web browser (notifications are only shown when the tab is hidden).
  bool get isWeb;

  /// Whether the OS has a dedicated notification settings screen the app can open (iOS / Android).
  bool get canOpenSystemSettings;

  /// Initializes the underlying notification system without requesting permission.
  Future<void> init(NotificationActionHandler onAction);

  /// Reads the current permission state without prompting.
  Future<NotificationPermission> checkPermission();

  /// Asks the OS or browser for notification permission (called in context from Settings, never on launch).
  Future<NotificationPermission> requestPermission();

  /// Opens the system's notification settings for this app (no-op on web).
  Future<void> openSystemSettings();

  /// Delivers [item] if the platform permits it (on web, only when the tab is hidden and permission is granted).
  Future<void> show(NotificationItem item, {required String denyLabel, required String allowLabel});

  /// Delivers a test notification at once, even in the foreground (Settings › Notifications › Send a test
  /// notification), so the person sees how one looks.
  Future<void> showTest({required String title, required String body});

  /// Cancels a previously shown notification by [id].
  Future<void> cancel(int id);

  void dispose();
}

/// Platform driver for the app icon badge (equals the Inbox count).
abstract interface class BadgeDriver {
  Future<void> setCount(int count);
}

/// Creates the real [NotificationDriver] for the current platform.
NotificationDriver createNotificationDriver() => platform.createPlatformNotificationDriver();

/// Creates the real [BadgeDriver] for the current platform.
BadgeDriver createBadgeDriver() => platform.createPlatformBadgeDriver();
