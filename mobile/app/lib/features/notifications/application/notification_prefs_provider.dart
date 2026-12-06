import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_cache.dart';
import '../data/notification_driver.dart';
import '../data/notification_driver_preview.dart';
import '../domain/notification_item.dart';

/// A permission state to preview instead of the system's (`?notif=ask|denied|granted` on the web, see `main`), or null.
final notificationPreviewProvider = Provider<NotificationPermission?>((ref) => null);

/// The permission state `?notif=` names, or null for another value.
NotificationPermission? notificationPreviewFromName(String? name) => switch (name) {
  'ask' => NotificationPermission.notDetermined,
  'denied' => NotificationPermission.denied,
  'granted' => NotificationPermission.granted,
  _ => null,
};

/// Platform notification driver; tests override with a fake.
final notificationDriverProvider = Provider<NotificationDriver>((ref) {
  final preview = ref.watch(notificationPreviewProvider);
  final driver = preview != null ? PreviewNotificationDriver(preview) : createNotificationDriver();
  ref.onDispose(driver.dispose);
  return driver;
});

/// Platform app icon badge driver; tests override with a fake.
final badgeDriverProvider = Provider<BadgeDriver>((ref) => createBadgeDriver());

/// Per-kind notification preferences (persisted on this device).
final notificationPrefsProvider = NotifierProvider<NotificationPrefsNotifier, NotificationPrefs>(
  NotificationPrefsNotifier.new,
);

class NotificationPrefsNotifier extends Notifier<NotificationPrefs> {
  bool _edited = false;

  @override
  NotificationPrefs build() {
    unawaited(_restore());
    return const NotificationPrefs();
  }

  Future<void> _restore() async {
    final raw = await ref.read(localCacheStoreProvider).read(notificationsPrefsKey);
    if (!ref.mounted || _edited || raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) {
        state = NotificationPrefs.fromJson(decoded);
      }
    } on Object {
      // Corrupt cache entry: keep defaults.
    }
  }

  /// Toggles one notification kind and persists the updated preferences.
  void setKind(NotificationKind kind, {required bool enabled}) {
    _edited = true;
    final next = state.withKind(kind, enabled: enabled);
    state = next;
    unawaited(ref.read(localCacheStoreProvider).write(notificationsPrefsKey, jsonEncode(next.toJson())));
  }
}

/// Current OS/browser permission state for local notifications.
/// Checks passively when watched (never prompts on launch) and again each time the app returns to the foreground (the
/// person may have changed it in the system's settings meanwhile); [request] asks in context.
final notificationPermissionProvider = NotifierProvider<NotificationPermissionNotifier, NotificationPermission>(
  NotificationPermissionNotifier.new,
);

class NotificationPermissionNotifier extends Notifier<NotificationPermission> {
  @override
  NotificationPermission build() {
    final lifecycle = AppLifecycleListener(onResume: () => unawaited(refresh()));
    ref.onDispose(lifecycle.dispose);
    unawaited(refresh());
    return NotificationPermission.unknown;
  }

  /// Passively reads the platform permission state without showing a prompt.
  Future<void> refresh() async {
    final perm = await ref.read(notificationDriverProvider).checkPermission();
    if (!ref.mounted) return;
    state = perm;
  }

  /// Requests notification permission from the OS or browser in context (Settings).
  Future<NotificationPermission> request() async {
    final perm = await ref.read(notificationDriverProvider).requestPermission();
    if (!ref.mounted) return perm;
    state = perm;
    return perm;
  }

  /// Opens the OS notification settings screen for this app (iOS / Android); the state is read again on return.
  Future<void> openSystemSettings() async {
    await ref.read(notificationDriverProvider).openSystemSettings();
    if (ref.mounted) await refresh();
  }

  /// Sends a test notification at once (only when allowed).
  Future<void> sendTest({required String title, required String body}) async {
    if (state != NotificationPermission.granted) return;
    await ref.read(notificationDriverProvider).showTest(title: title, body: body);
  }
}

/// Whether the current platform can open system notification settings (iOS / Android).
final canOpenNotificationSettingsProvider = Provider<bool>(
  (ref) => ref.watch(notificationDriverProvider).canOpenSystemSettings,
);
