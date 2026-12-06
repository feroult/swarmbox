import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';
import '../../sysop/application/commands.dart' show CommandFailure;
import '../../sysop/presentation/command_words.dart';
import '../application/settings_provider.dart';
import '../application/sysop_settings_provider.dart';
import '../domain/sysop_settings.dart';
import 'sysop_words.dart';

/// Settings › Sysop: the autonomy level now and what it means; on a box of 1.14, then its brain, model, countdown and
/// summaries (each a pushed list with checkmarks) and two native switches, each with its footer line. Where this phone
/// can change them, the rows push their lists; elsewhere (the Studio's read-only view, an older box) they only show,
/// and say they are changed on the box.
class SysopSection extends ConsumerWidget {
  const SysopSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final info = ref.watch(settingsProvider);
    final settings = info.hasSysop ? ref.watch(sysopSettingsProvider) : null;
    final level = info.autonomy.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(settings == null ? l10n.settingsSysopSection : l10n.settingsSysopHead),
        SetGroup(
          children: [
            if (!info.hasSysop)
              SetRow(label: l10n.settingsNoSysop, labelColor: c.textMuted)
            else if (info.canEditAutonomy)
              SetRow(
                key: const Key('autonomy'),
                label: l10n.settingsAutonomy,
                value: l10n.autonomyName(level),
                semanticsLabel: '${l10n.settingsAutonomy}, ${l10n.autonomyName(level)}',
                onTap: () => context.push(Routes.autonomy),
              )
            else
              SetRow(key: const Key('autonomy'), label: l10n.autonomyName(level), detail: l10n.autonomyMeaning(level)),
          ],
        ),
        if (info.hasSysop)
          SetFoot(
            info.canEditAutonomy ? l10n.autonomyMeaning(level) : l10n.settingsAutonomyWhere,
            key: const Key('autonomy-foot'),
          ),
        if (settings != null) _SysopSettingsGroups(settings),
      ],
    );
  }
}

/// The 1.14 settings under the autonomy.
class _SysopSettingsGroups extends ConsumerStatefulWidget {
  const _SysopSettingsGroups(this.s);

  final SysopSettings s;

  @override
  ConsumerState<_SysopSettingsGroups> createState() => _SysopSettingsGroupsState();
}

class _SysopSettingsGroupsState extends ConsumerState<_SysopSettingsGroups> {
  /// The switch being sent: it shows the value asked and waits, disabled, for the box.
  String? _sending;
  bool? _asked;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = widget.s;
    final edit = s.editable;

    Widget list(SysopChoiceKind kind, String? value) {
      final title = sysopChoiceTitle(l10n, kind);
      return SetRow(
        key: Key('sysop-${kind.name}'),
        label: title,
        value: value,
        semanticsLabel: value == null ? title : '$title, $value',
        chevron: edit,
        onTap: edit ? () => context.push(Routes.sysopSetting(kind.name)) : null,
      );
    }

    Widget toggle(String id, String label, String foot, bool? value, Future<void> Function(bool on) send) {
      final sending = _sending == id;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          SetGroup(
            children: [
              SetRow(
                key: Key('sysop-$id'),
                label: label,
                chevron: false,
                trailing: adaptiveSwitch(
                  key: Key('sysop-$id-switch'),
                  value: sending ? _asked! : value ?? false,
                  onChanged: edit && value != null && _sending == null ? (on) => _toggle(id, on, send) : null,
                ),
              ),
            ],
          ),
          SetFoot(foot, key: Key('sysop-$id-foot')),
        ],
      );
    }

    final writer = ref.read(sysopSettingsWriterProvider);
    return Column(
      key: const Key('sysop-settings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        SetGroup(
          children: [
            if (s.brain != null) list(SysopChoiceKind.brain, brainName(l10n, s.brain!)),
            if (s.model != null) list(SysopChoiceKind.model, modelName(l10n, s.model!)),
            if (s.countdown != null) list(SysopChoiceKind.countdown, countdownName(l10n, s.countdown!)),
            if (s.summaries != null) list(SysopChoiceKind.summaries, summariesName(l10n, s.summaries!)),
          ],
        ),
        SetFoot(edit ? l10n.sysopSettingsFoot : l10n.sysopSettingsWhere, key: const Key('sysop-settings-foot')),
        if (s.autoname != null)
          toggle('autoname', l10n.sysopAutoname, l10n.sysopAutonameFoot, s.autoname, (on) => writer.autoname(on: on)),
        if (s.autocontext != null)
          toggle(
            'autocontext',
            l10n.sysopAutocontext,
            l10n.sysopAutocontextFoot,
            s.autocontext,
            (on) => writer.autocontext(on: on),
          ),
      ],
    );
  }

  Future<void> _toggle(String id, bool on, Future<void> Function(bool on) send) async {
    setState(() {
      _sending = id;
      _asked = on;
    });
    try {
      await send(on);
    } on CommandFailure catch (f) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
      }
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }
}
