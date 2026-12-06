import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/presentation/set_list.dart';
import '../../notifications/application/notification_prefs_provider.dart';
import '../../notifications/domain/notification_item.dart';

/// Settings › Notifications (mobile plan M26, M76): asks for the OS/browser permission in context (never on launch),
/// and after a denial opens the system's settings for the app. The per-kind switches, persisted on this device, are off
/// and disabled until the permission is granted (the foot says why); once it is, a row sends a test notification. The
/// permission is read again whenever the app returns to the foreground.
class NotificationsSection extends ConsumerWidget {
  const NotificationsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = SbColors.of(context);
    final prefs = ref.watch(notificationPrefsProvider);
    final permission = ref.watch(notificationPermissionProvider);
    final canOpenSystem = ref.watch(canOpenNotificationSettingsProvider);
    final granted = permission == NotificationPermission.granted;
    final permissionNotifier = ref.read(notificationPermissionProvider.notifier);

    void toggle(NotificationKind kind, bool enabled) {
      ref.read(notificationPrefsProvider.notifier).setKind(kind, enabled: enabled);
      ref.read(hapticsProvider).selection();
    }

    final foot = switch (permission) {
      NotificationPermission.granted => l10n.notifFootGranted,
      NotificationPermission.denied => canOpenSystem ? l10n.notifFootDeniedSystem : l10n.notifFootDeniedWeb,
      NotificationPermission.unsupported => l10n.notifFootUnsupported,
      NotificationPermission.unknown || NotificationPermission.notDetermined => l10n.notifFootAsk,
    };

    Widget kind(NotificationKind kind, String label) => _KindSwitchRow(
      rowKey: Key('notif-kind-${kind.name}'),
      switchKey: Key('notif-switch-${kind.name}'),
      label: label,
      // Off while nothing can be sent, so a switch never says "on" for a notification that will not come.
      value: granted && prefs.isEnabled(kind),
      onChanged: granted ? (v) => toggle(kind, v) : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.notifSection),
        SetGroup(
          children: [
            if (permission == NotificationPermission.notDetermined)
              SetRow(
                key: const Key('notif-enable'),
                label: l10n.notifEnable,
                labelColor: c.accent,
                value: l10n.notifEnableValue,
                onTap: () {
                  ref.read(hapticsProvider).selection();
                  unawaited(permissionNotifier.request());
                },
              ),
            if (permission == NotificationPermission.denied)
              canOpenSystem
                  ? SetRow(
                      key: const Key('notif-denied'),
                      label: isCupertino(context) ? l10n.notifTurnOnIos : l10n.notifTurnOnAndroid,
                      labelColor: c.accent,
                      onTap: () {
                        ref.read(hapticsProvider).selection();
                        unawaited(permissionNotifier.openSystemSettings());
                      },
                    )
                  : SetRow(key: const Key('notif-denied'), label: l10n.notifEnable, value: l10n.notifBlockedValue),
            kind(NotificationKind.approval, l10n.notifApprovals),
            kind(NotificationKind.question, l10n.notifQuestions),
            kind(NotificationKind.blockedAgent, l10n.notifBlockedAgents),
            kind(NotificationKind.finishedGoal, l10n.notifFinishedGoals),
            kind(NotificationKind.sysopNotice, l10n.notifSysopNotices),
            if (granted)
              SetRow(
                key: const Key('notif-test'),
                label: l10n.notifSendTest,
                labelColor: c.accent,
                chevron: false,
                onTap: () {
                  ref.read(hapticsProvider).selection();
                  unawaited(permissionNotifier.sendTest(title: l10n.notifTestTitle, body: l10n.notifTestBody));
                },
              ),
          ],
        ),
        SetFoot(foot, key: const Key('notif-foot')),
      ],
    );
  }
}

class _KindSwitchRow extends StatelessWidget {
  const _KindSwitchRow({
    required this.rowKey,
    required this.switchKey,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final Key rowKey;
  final Key switchKey;
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SetRow(
    key: rowKey,
    label: label,
    // Dimmed with its switch while the permission is missing, as the system's own settings show what does not apply.
    labelColor: onChanged == null ? SbColors.of(context).textDim : null,
    chevron: false,
    trailing: adaptiveSwitch(key: switchKey, value: value, onChanged: onChanged),
  );
}
