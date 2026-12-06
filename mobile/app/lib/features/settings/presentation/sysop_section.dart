import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';
import '../application/settings_provider.dart';

/// Settings › Sysop autonomy: the level now and what it means. Where this phone can change it, the row pushes the
/// list of levels (Settings › Autonomy); elsewhere (the Studio's read-only view, a box without the sysop's commands) it
/// only shows it, and says it is changed on the box.
class SysopSection extends ConsumerWidget {
  const SysopSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final info = ref.watch(settingsProvider);
    final level = info.autonomy.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.settingsSysopSection),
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
      ],
    );
  }
}
