import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/presentation/large_title_frame.dart';
import '../../common/presentation/set_list.dart';
import '../application/settings_provider.dart';
import 'appearance_section.dart';
import 'feedback_section.dart';
import 'help_section.dart';
import 'language_section.dart';
import 'notifications_section.dart';
import 'sysop_section.dart';

/// 10 · Settings, for the app: at the top one row with the box's name that opens its own page (the Box hub, where
/// its connection, previews, usage, settings and facts are), then the appearance, the language, the sysop's autonomy,
/// notifications, feedback, help, this device (its name, Forget this box) and the app's version. Each section is its
/// own widget; this screen only puts them in order, under the platform's collapsing title.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final info = ref.watch(settingsProvider);
    final box = info.boxName;
    return LargeTitleFrame(
      title: l10n.settingsTitle,
      listKey: const Key('settings'),
      children: [
        if (box != null)
          SetGroup(
            children: [
              SetRow(
                key: const Key('to-hub'),
                label: box,
                detail: l10n.settingsHubRowDetail,
                leading: const SbCubeMark(size: 30),
                // The hub is the box's page: it opens as from home, so Back from it goes home, not here again.
                onTap: () => context.go(Routes.box),
              ),
            ],
          ),
        AppearanceSection(first: box == null),
        const LanguageSection(),
        if (box != null) const SysopSection(),
        const NotificationsSection(),
        const FeedbackSection(),
        const HelpSection(),
        if (box != null) ...[
          SetHead(l10n.settingsDeviceSection),
          if (info.canForget) ...[
            SetGroup(
              children: [
                if (info.deviceName != null) SetRow(label: l10n.settingsName, value: info.deviceName),
                if (info.deviceId != null) SetRow(label: l10n.settingsDeviceId, value: info.deviceId),
                if (info.pairedAt != null)
                  SetRow(
                    label: l10n.settingsPaired,
                    value: DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
                        .format(info.pairedAt!.toLocal()),
                  ),
                SetRow(
                  key: const Key('forget'),
                  label: l10n.settingsForget,
                  labelColor: c.danger,
                  chevron: false,
                  onTap: () => _forget(context, ref, box),
                ),
              ],
            ),
            SetFoot(l10n.settingsForgetLine),
          ] else
            SetFoot(l10n.settingsForgetNotHere, key: const Key('forget-not-here'), first: true),
        ],
        SetHead(l10n.settingsAboutAppSection),
        SetGroup(
          children: [SetRow(label: l10n.settingsAppVersion, value: info.appVersion)],
        ),
      ],
    );
  }

  /// Asks first (the step back is a new pairing), then forgets the box here and returns to Connect.
  Future<void> _forget(BuildContext context, WidgetRef ref, String box) async {
    final l10n = context.l10n;
    final sure = await showConfirm(
      context,
      key: const Key('forget-dialog'),
      title: l10n.forgetTitle(box),
      body: l10n.forgetBody(box),
      confirmLabel: l10n.forgetConfirm,
      destructive: true,
      confirmKey: const Key('forget-confirm'),
      cancelKey: const Key('forget-cancel'),
    );
    if (!sure || !context.mounted) return;
    await ref.read(settingsActionsProvider).forgetCurrentBox();
    if (context.mounted) context.go(Routes.sysop); // no box: home is Connect
  }
}
