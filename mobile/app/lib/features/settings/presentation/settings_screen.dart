import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../connection/domain/connection_info.dart';
import '../application/settings_provider.dart';
import '../application/theme_flavor.dart';
import 'language_section.dart';

/// 10 · Settings (design.css `.set-h`, `.set`, `.set-row`): this box (its name, where it is, the connection's
/// diagnostics), the appearance (Mocha or Latte), the sysop's autonomy (shown, with what it means; it is changed on
/// the box), this device (its name, Forget this box) and the versions.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final flavor = ref.watch(themeFlavorProvider);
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
              ],
            ),
          ],
          SetHead(l10n.settingsAppearance, first: box == null),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SbSegmented<SbFlavor>(
              key: const Key('theme'),
              options: [for (final f in SbFlavor.values) (f, f.label)],
              selected: flavor,
              onChanged: (f) => ref.read(themeFlavorProvider.notifier).set(f),
            ),
          ),
          const LanguageSection(),
          if (box != null) ...[
            SetHead(l10n.settingsSysopSection),
            SetGroup(
              children: [
                if (info.hasSysop)
                  SetRow(
                    key: const Key('autonomy'),
                    label: l10n.autonomyName(info.autonomy.name),
                    detail: l10n.autonomyMeaning(info.autonomy.name),
                  )
                else
                  SetRow(label: l10n.settingsNoSysop, labelColor: c.textMuted),
              ],
            ),
            if (info.hasSysop) _Note(l10n.settingsAutonomyWhere),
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
              _Note(l10n.settingsForgetLine),
            ] else
              _Note(l10n.settingsForgetNotHere, key: const Key('forget-not-here')),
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
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) {
        final c = SbColors.of(dialog);
        return AlertDialog(
          key: const Key('forget-dialog'),
          backgroundColor: c.surfaceRaised,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(
            l10n.forgetTitle(box), // sans 17/22 · 600
            style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
          ),
          content: Text(
            l10n.forgetBody(box),
            style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const Key('forget-cancel'),
                    style: FilledButton.styleFrom(backgroundColor: c.quiet, foregroundColor: c.text, elevation: 0),
                    onPressed: () => Navigator.of(dialog).pop(false),
                    child: Text(l10n.cancel),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const Key('forget-confirm'),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.danger,
                      foregroundColor: c.background,
                      elevation: 0,
                    ),
                    onPressed: () => Navigator.of(dialog).pop(true),
                    child: Text(l10n.forgetConfirm),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
    if (sure != true || !context.mounted) return;
    await ref.read(settingsActionsProvider).forgetCurrentBox();
    if (context.mounted) context.go(Routes.sysop); // no box: home is Connect
  }
}

/// A line under a group: what it means, mono 11/16, dim, on the row's text start.
class _Note extends StatelessWidget {
  const _Note(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(30, 8, 30, 0),
    child: Text(
      text,
      style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: SbColors.of(context).textDim),
    ),
  );
}
