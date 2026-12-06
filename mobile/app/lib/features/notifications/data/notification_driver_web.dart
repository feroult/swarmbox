import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../domain/notification_item.dart';
import 'notification_driver.dart';

/// Browser Notification API driver for the web build (mobile plan M26).
/// Only fires notifications when the browser tab is hidden (`document.visibilityState == 'hidden'`) and permission is
/// granted.
final class WebNotificationDriver implements NotificationDriver {
  NotificationActionHandler? _onAction;
  final Map<int, web.Notification> _open = {};

  bool get _supported => globalContext.has('Notification');

  @override
  bool get isWeb => true;

  @override
  bool get canOpenSystemSettings => false;

  @override
  Future<void> init(NotificationActionHandler onAction) async {
    _onAction = onAction;
  }

  @override
  Future<NotificationPermission> checkPermission() async {
    if (!_supported) return NotificationPermission.unsupported;
    return _mapPermission(web.Notification.permission);
  }

  @override
  Future<NotificationPermission> requestPermission() async {
    if (!_supported) return NotificationPermission.unsupported;
    try {
      final result = (await web.Notification.requestPermission().toDart).toDart;
      return _mapPermission(result);
    } on Object {
      return NotificationPermission.denied;
    }
  }

  @override
  Future<void> openSystemSettings() async {
    // Browsers manage notification permission from the address bar; there is no system app settings screen.
  }

  @override
  Future<void> show(NotificationItem item, {required String denyLabel, required String allowLabel}) async {
    if (!_supported) return;
    if (web.Notification.permission != 'granted') return;
    // On the web, only notify when the tab is hidden (mobile plan M26).
    if (web.document.visibilityState != 'hidden') return;
    try {
      final options = web.NotificationOptions(body: item.body, tag: item.tag ?? item.dedupeKey);
      final notification = web.Notification(item.title, options);
      notification.onclick = (web.Event _) {
        web.window.focus();
        notification.close();
        _onAction?.call(NotificationActionEvent(route: item.route, approvalId: item.approvalId));
      }.toJS;
      _open[item.id] = notification;
    } on Object {
      // Browser blocked or unsupported options: fail open.
    }
  }

  @override
  Future<void> showTest({required String title, required String body}) async {
    if (!_supported || web.Notification.permission != 'granted') return;
    try {
      web.Notification(title, web.NotificationOptions(body: body, tag: 'swarmbox-test'));
    } on Object {
      // Browser blocked it: fail open.
    }
  }

  @override
  Future<void> cancel(int id) async {
    final existing = _open.remove(id);
    try {
      existing?.close();
    } on Object {
      // Best-effort.
    }
  }

  @override
  void dispose() {
    _onAction = null;
    _open.clear();
  }

  NotificationPermission _mapPermission(String raw) => switch (raw) {
    'granted' => NotificationPermission.granted,
    'denied' => NotificationPermission.denied,
    _ => NotificationPermission.notDetermined,
  };
}

/// Web Badging API (`navigator.setAppBadge` / `clearAppBadge`), guarded for browsers without it.
final class WebBadgeDriver implements BadgeDriver {
  @override
  Future<void> setCount(int count) async {
    try {
      final nav = web.window.navigator as JSObject;
      if (count > 0) {
        if (nav.has('setAppBadge')) {
          final promise = nav.callMethod<JSPromise<JSAny?>?>('setAppBadge'.toJS, count.toJS);
          await promise?.toDart;
        }
      } else {
        if (nav.has('clearAppBadge')) {
          final promise = nav.callMethod<JSPromise<JSAny?>?>('clearAppBadge'.toJS);
          await promise?.toDart;
        }
      }
    } on Object {
      // Badging API is optional on the web: fail open.
    }
  }
}

NotificationDriver createPlatformNotificationDriver() => WebNotificationDriver();

BadgeDriver createPlatformBadgeDriver() => WebBadgeDriver();
