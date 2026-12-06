import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../connection/domain/connection_info.dart';
import '../../previews/application/previews_provider.dart';
import '../../previews/presentation/previews_entry.dart';
import '../application/settings_provider.dart';
import 'appearance_section.dart';
import 'language_section.dart';
import 'sysop_section.dart';
import 'usage_section.dart';

/// 10 · Settings (design.css `.set-h`, `.set`, `.set-row`): this box (its name, where it is, the connection's
/// diagnostics), the appearance (System, Mocha or Latte), the sysop's autonomy (its level, changed from here where the box
/// lets this phone), this device (its name, Forget this box) and the versions.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final info = ref.watch(settingsProvider);
    final box = info.boxName;
    return ScreenFrame(
      title: l10n.settingsTitle,
      child: ListView(
        key: const Key('settings'),
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (box != null) ...[
            SetHead(l10n.settingsBoxSection, first: true),
            SetGroup(
              children: [
                SetRow(label: l10n.settingsName, value: box),
                SetRow(
                  label: l10n.settingsAddress,
                  value: info.address ?? (info.source == ConnectionSource.paired ? null : l10n.settingsInTheApp),
                ),
                SetRow(
                  key: const Key('to-connection'),
                  label: l10n.settingsConnection,
                  leading: SbStateDot(_dot(info.health)),
                  value: _healthWord(context, info.health),
                  onTap: () => context.push(Routes.connection),
                ),
                if (ref.watch(previewsAvailableProvider)) const PreviewsEntry(),
              ],
            ),
          ],
          if (box != null) const UsageSection(),
          AppearanceSection(first: box == null),
          const LanguageSection(),
          if (box != null) ...[
            const SysopSection(),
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
          SetHead(l10n.settingsAboutSection),
          SetGroup(
            children: [
              SetRow(label: l10n.settingsAppVersion, value: info.appVersion),
              if (info.apiVersion != null) SetRow(label: l10n.settingsApiVersion, value: info.apiVersion),
              if (info.boxVersion != null) SetRow(label: l10n.settingsBoxVersion, value: info.boxVersion),
            ],
          ),
        ],
      ),
    );
  }

  static SbDot _dot(ConnectionHealth? health) => switch (health) {
    ConnectionHealth.live => SbDot.done,
    ConnectionHealth.connecting => SbDot.working,
    ConnectionHealth.reconnecting => SbDot.blocked,
    ConnectionHealth.needsLogin || ConnectionHealth.incompatible => SbDot.error,
    null => SbDot.idle,
  };

  static String? _healthWord(BuildContext context, ConnectionHealth? health) {
    final l10n = context.l10n;
    return switch (health) {
      ConnectionHealth.live => l10n.connectionLive,
      ConnectionHealth.connecting => l10n.connectionConnecting,
      ConnectionHealth.reconnecting => l10n.connectionReconnecting,
      ConnectionHealth.needsLogin => l10n.connectionNeedsLogin,
      ConnectionHealth.incompatible => l10n.connectionIncompatible,
      null => null,
    };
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
