import '../domain/notification_item.dart';
import 'notification_driver.dart';

/// A stand-in for the system's notifications, starting at [permission], for a screenshot of Settings › Notifications
/// in each permission state on the web (`?notif=ask|denied|granted`, web and debug builds only). It behaves as a phone
/// does: asking grants, and the system's settings exist (opening them grants too, as if the person turned them on).
final class PreviewNotificationDriver implements NotificationDriver {
  PreviewNotificationDriver(this.permission);

  NotificationPermission permission;

  @override
  bool get isWeb => false;

  @override
  bool get canOpenSystemSettings => true;

  @override
  Future<void> init(NotificationActionHandler onAction) async {}

  @override
  Future<NotificationPermission> checkPermission() async => permission;

  @override
  Future<NotificationPermission> requestPermission() async {
    if (permission == NotificationPermission.notDetermined) permission = NotificationPermission.granted;
    return permission;
  }

  @override
  Future<void> openSystemSettings() async => permission = NotificationPermission.granted;

  @override
  Future<void> show(NotificationItem item, {required String denyLabel, required String allowLabel}) async {}

  @override
  Future<void> showTest({required String title, required String body}) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  void dispose() {}
}
