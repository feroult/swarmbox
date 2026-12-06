import 'dart:async';
import 'dart:convert';

import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:app_settings/app_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../router/routes.dart';
import '../domain/notification_item.dart';
import 'notification_driver.dart';

const _denyActionId = 'deny';
const _allowActionId = 'allow';
const _approvalCategoryId = 'swarmbox_approval';
const _testNotificationId = 0x7e57;

/// Mobile / desktop local notifications via `flutter_local_notifications` (no Firebase, no analytics).
final class IoNotificationDriver implements NotificationDriver {
  IoNotificationDriver({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  NotificationActionHandler? _onAction;
  bool _initialized = false;
  bool _askedBefore = false;

  @override
  bool get isWeb => false;

  @override
  bool get canOpenSystemSettings =>
      defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> init(NotificationActionHandler onAction) async {
    _onAction = onAction;
    if (_initialized) return;
    _initialized = true;
    try {
      final settings = InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Never request permission on launch (mobile plan M26).
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              _approvalCategoryId,
              actions: [
                DarwinNotificationAction.plain(
                  _denyActionId,
                  'Deny',
                  options: const {DarwinNotificationActionOption.destructive},
                ),
                // Allow opens the app so step-up can run; never acts silently.
                DarwinNotificationAction.plain(
                  _allowActionId,
                  'Allow',
                  options: const {DarwinNotificationActionOption.foreground},
                ),
              ],
            ),
          ],
        ),
        linux: const LinuxInitializationSettings(defaultActionName: 'Open'),
      );
      await _plugin.initialize(settings: settings, onDidReceiveNotificationResponse: _handleResponse);
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final response = launch?.notificationResponse;
      if ((launch?.didNotificationLaunchApp ?? false) && response != null) {
        _handleResponse(response);
      }
    } on Object {
      // Plugin channel unavailable (e.g. headless test binding): fail open.
    }
  }

  void _handleResponse(NotificationResponse response) {
    final handler = _onAction;
    if (handler == null) return;
    final decoded = _decodePayload(response.payload);
    final isDeny = response.actionId == _denyActionId;
    handler(NotificationActionEvent(route: decoded.route, approvalId: decoded.approvalId, isDeny: isDeny));
  }

  @override
  Future<NotificationPermission> checkPermission() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        final enabled = await android?.areNotificationsEnabled();
        if (enabled == true) return NotificationPermission.granted;
        return _askedBefore ? NotificationPermission.denied : NotificationPermission.notDetermined;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        final perms = await ios?.checkPermissions();
        if (perms == null) return NotificationPermission.notDetermined;
        if (perms.isEnabled) return NotificationPermission.granted;
        return _askedBefore ? NotificationPermission.denied : NotificationPermission.notDetermined;
      }
      return NotificationPermission.unsupported;
    } on Object {
      return NotificationPermission.unsupported;
    }
  }

  @override
  Future<NotificationPermission> requestPermission() async {
    _askedBefore = true;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        final granted = await android?.requestNotificationsPermission();
        return granted == true ? NotificationPermission.granted : NotificationPermission.denied;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        final granted = await ios?.requestPermissions(alert: true, badge: true, sound: true);
        return granted == true ? NotificationPermission.granted : NotificationPermission.denied;
      }
      return NotificationPermission.unsupported;
    } on Object {
      return NotificationPermission.denied;
    }
  }

  @override
  Future<void> openSystemSettings() async {
    if (!canOpenSystemSettings) return;
    try {
      await AppSettings.openAppSettings(type: AppSettingsType.notification);
    } on Object {
      // Best-effort platform call.
    }
  }

  @override
  Future<void> show(NotificationItem item, {required String denyLabel, required String allowLabel}) async {
    try {
      final (channelId, channelName, importance, priority) = switch (item.urgency) {
        NotificationUrgency.urgent => ('swarmbox_urgent', 'Urgent', Importance.high, Priority.high),
        NotificationUrgency.warn => (
          'swarmbox_warn',
          'Attention',
          Importance.defaultImportance,
          Priority.defaultPriority,
        ),
        NotificationUrgency.info => ('swarmbox_info', 'Updates', Importance.low, Priority.low),
      };
      final actions = item.kind == NotificationKind.approval && item.approvalId != null
          ? <AndroidNotificationAction>[
              AndroidNotificationAction(_denyActionId, denyLabel, cancelNotification: true),
              // Allow opens the app for step-up, never approves silently.
              AndroidNotificationAction(_allowActionId, allowLabel, cancelNotification: true, showsUserInterface: true),
            ]
          : null;
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          importance: importance,
          priority: priority,
          tag: item.tag,
          actions: actions,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: item.urgency != NotificationUrgency.info,
          categoryIdentifier: item.kind == NotificationKind.approval ? _approvalCategoryId : null,
          threadIdentifier: item.kind.name,
        ),
      );
      final payload = jsonEncode(<String, Object?>{'route': item.route, 'approvalId': item.approvalId});
      await _plugin.show(
        id: item.id,
        title: item.title,
        body: item.body,
        notificationDetails: details,
        payload: payload,
      );
    } on Object {
      // Best-effort local notification.
    }
  }

  @override
  Future<void> showTest({required String title, required String body}) async {
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'swarmbox_warn',
          'Attention',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentBanner: true, presentList: true, presentSound: true),
      );
      await _plugin.show(id: _testNotificationId, title: title, body: body, notificationDetails: details);
    } on Object {
      // Best-effort local notification.
    }
  }

  @override
  Future<void> cancel(int id) async {
    try {
      await _plugin.cancel(id: id);
    } on Object {
      // Best-effort.
    }
  }

  @override
  void dispose() {
    _onAction = null;
  }
}

({String route, String? approvalId}) _decodePayload(String? payload) {
  if (payload == null || payload.isEmpty) return (route: Routes.sysop, approvalId: null);
  try {
    final map = jsonDecode(payload);
    if (map is Map<String, Object?>) {
      final route = map['route'] as String? ?? Routes.sysop;
      final approvalId = map['approvalId'] as String?;
      return (route: route, approvalId: approvalId);
    }
  } on Object {
    // Fall back to home.
  }
  return (route: Routes.sysop, approvalId: null);
}

/// App icon badge via `app_badge_plus` (no Firebase, no analytics).
final class IoBadgeDriver implements BadgeDriver {
  @override
  Future<void> setCount(int count) async {
    try {
      if (!await AppBadgePlus.isSupported()) return;
      await AppBadgePlus.updateBadge(count < 0 ? 0 : count);
    } on Object {
      // Unsupported launcher or test binding: fail open.
    }
  }
}

NotificationDriver createPlatformNotificationDriver() => IoNotificationDriver();

BadgeDriver createPlatformBadgeDriver() => IoBadgeDriver();
