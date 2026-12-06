import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../application/admin_provider.dart';
import '../domain/admin.dart';
import 'admin_load.dart';
import 'job_sheet.dart';

/// Addons (M56): the box's agents and services as a grouped list of native switches. A switch turned starts its job
/// (its row shows the ring meanwhile; a tap opens the sheet); the services' footer names those whose change restarts
/// the box's web service.
class AddonsScreen extends ConsumerWidget {
  const AddonsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final busy = {
      for (final j in ref.watch(adminJobsProvider))
        if (j.running && j.target != null) j.target!: j,
    };
    return ScreenFrame(
      title: l10n.adminAddons,
      child: AdminLoad(
        key: const Key('addons'),
        value: ref.watch(adminAddonsProvider),
        onRefresh: () => ref.refresh(adminAddonsProvider.future),
        data: (addons) {
          final agents = addons.where((a) => a.isAgent).toList();
          final services = addons.where((a) => !a.isAgent).toList();
          final restarting = [
            for (final a in services)
              if (a.restartsService) a.name,
          ];
          return [
            if (agents.isNotEmpty) ...[
              SetHead(l10n.adminAddonsAgentsHead, first: true),
              SetGroup(
                children: [for (final a in agents) _AddonRow(addon: a, job: busy[a.name])],
              ),
              SetFoot(l10n.adminAddonsAgentsFoot),
            ],
            if (services.isNotEmpty) ...[
              SetHead(l10n.adminAddonsServicesHead),
              SetGroup(
                children: [for (final a in services) _AddonRow(addon: a, job: busy[a.name])],
              ),
              if (restarting.isNotEmpty) SetFoot(l10n.adminAddonsRestartFoot(restarting.join(', '))),
            ],
          ];
        },
      ),
    );
  }
}

class _AddonRow extends ConsumerWidget {
  const _AddonRow({required this.addon, this.job});

  final AdminAddon addon;
  final AdminJob? job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = job;
    final canTurn = addon.installed ? addon.canRemove : true;
    return SetRow(
      key: Key('addon-${addon.name}'),
      label: addon.description ?? addon.name,
      detail: [addon.name, ?addon.version].join(' · '),
      trailing: running != null
          ? JobRing(job: running, size: 26)
          : adaptiveSwitch(
              key: Key('addon-switch-${addon.name}'),
              value: addon.installed,
              onChanged: canTurn
                  ? (on) {
                      ref.read(hapticsProvider).selection();
                      unawaited(runAdminWrite(context, ref, (c) => c.addon(addon.name, enable: on)));
                    }
                  : null,
            ),
      onTap: running != null ? () => unawaited(showJobSheet(context, running.id)) : null,
      chevron: false,
    );
  }
}
