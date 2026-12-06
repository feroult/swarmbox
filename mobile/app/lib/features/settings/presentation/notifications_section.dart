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

/// Settings › Notifications (mobile plan M26): asks for OS/browser permission in context (never on launch), opens
/// system notification settings when denied on mobile, and exposes per-kind switches persisted on this device.
class NotificationsSection extends ConsumerWidget {
  const NotificationsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = SbColors.of(context);
    final prefs = ref.watch(notificationPrefsProvider);
    final permission = ref.watch(notificationPermissionProvider);
    final canOpenSystem = ref.watch(canOpenNotificationSettingsProvider);
    final supported = permission != NotificationPermission.unsupported;

    void toggle(NotificationKind kind, bool enabled) {
      ref.read(notificationPrefsProvider.notifier).setKind(kind, enabled: enabled);
      ref.read(hapticsProvider).selection();
      // Turning a kind on before permission has been asked triggers the prompt in context.
      if (enabled && permission == NotificationPermission.notDetermined) {
        unawaited(ref.read(notificationPermissionProvider.notifier).request());
      }
    }

    final foot = switch (permission) {
      NotificationPermission.granted => l10n.notifFootGranted,
      NotificationPermission.denied => canOpenSystem ? l10n.notifFootDeniedSystem : l10n.notifFootDeniedWeb,
      NotificationPermission.unsupported => l10n.notifFootUnsupported,
      NotificationPermission.unknown || NotificationPermission.notDetermined => l10n.notifFootAsk,
    };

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
                  unawaited(ref.read(notificationPermissionProvider.notifier).request());
                },
              ),
            if (permission == NotificationPermission.denied)
              SetRow(
                key: const Key('notif-denied'),
                label: canOpenSystem ? l10n.notifOpenSystemSettings : l10n.notifEnable,
                value: l10n.notifBlockedValue,
                chevron: canOpenSystem,
                onTap: canOpenSystem
                    ? () {
                        ref.read(hapticsProvider).selection();
                        unawaited(ref.read(notificationPermissionProvider.notifier).openSystemSettings());
                      }
                    : null,
              ),
            _KindSwitchRow(
              rowKey: const Key('notif-kind-approval'),
              switchKey: const Key('notif-switch-approval'),
              label: l10n.notifApprovals,
              value: supported && prefs.approvals,
              onChanged: supported ? (v) => toggle(NotificationKind.approval, v) : null,
            ),
            _KindSwitchRow(
              rowKey: const Key('notif-kind-question'),
              switchKey: const Key('notif-switch-question'),
              label: l10n.notifQuestions,
              value: supported && prefs.questions,
              onChanged: supported ? (v) => toggle(NotificationKind.question, v) : null,
            ),
            _KindSwitchRow(
              rowKey: const Key('notif-kind-blocked'),
              switchKey: const Key('notif-switch-blocked'),
              label: l10n.notifBlockedAgents,
              value: supported && prefs.blockedAgents,
              onChanged: supported ? (v) => toggle(NotificationKind.blockedAgent, v) : null,
            ),
            _KindSwitchRow(
              rowKey: const Key('notif-kind-goal'),
              switchKey: const Key('notif-switch-goal'),
              label: l10n.notifFinishedGoals,
              value: supported && prefs.finishedGoals,
              onChanged: supported ? (v) => toggle(NotificationKind.finishedGoal, v) : null,
            ),
            _KindSwitchRow(
              rowKey: const Key('notif-kind-sysop'),
              switchKey: const Key('notif-switch-sysop'),
              label: l10n.notifSysopNotices,
              value: supported && prefs.sysopNotices,
              onChanged: supported ? (v) => toggle(NotificationKind.sysopNotice, v) : null,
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
    chevron: false,
    trailing: adaptiveSwitch(key: switchKey, value: value, onChanged: onChanged),
  );
}
