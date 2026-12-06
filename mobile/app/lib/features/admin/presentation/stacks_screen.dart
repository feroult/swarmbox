import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../previews/presentation/swipe_row.dart';
import '../application/admin_provider.dart';
import '../domain/admin.dart';
import 'admin_load.dart';
import 'admin_words.dart';
import 'job_sheet.dart';
import 'trust_request_block.dart';

/// Stacks (M56): the box's disk and what no stack uses, "Free space" (a confirm that says how much), then the
/// projects with a devenv and their state. A project swipes to Build again; one waiting for trust is trusted with a
/// tap (as from the Inbox). Pull down to read it again.
class StacksScreen extends ConsumerWidget {
  const StacksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final building = {
      for (final j in ref.watch(adminJobsProvider))
        if (j.running && j.target != null) j.target!: j,
    };
    return ScreenFrame(
      title: l10n.adminStacks,
      child: AdminLoad(
        key: const Key('stacks'),
        value: ref.watch(adminStacksProvider),
        onRefresh: () => ref.refresh(adminStacksProvider.future),
        data: (stacks) {
          if (!stacks.available) return [AdminEmpty(l10n.adminStacksUnavailable)];
          final reclaim = stacks.reclaimableBytes ?? 0;
          return [
            SetGroup(
              children: [
                if (stacks.storeFreeBytes != null)
                  SetRow(label: l10n.adminStoreFree, value: context.bytes(stacks.storeFreeBytes!)),
                SetRow(
                  key: const Key('stacks-free-space'),
                  label: l10n.adminFreeSpace,
                  labelColor: reclaim > 0 ? c.accent : c.textMuted,
                  value: reclaim > 0 ? context.bytes(reclaim) : l10n.adminFreeSpaceNothing,
                  chevron: false,
                  onTap: reclaim > 0 ? () => unawaited(_freeSpace(context, ref, reclaim)) : null,
                ),
              ],
            ),
            if (reclaim > 0) SetFoot(l10n.adminStoreReclaimable),
            SetHead(l10n.adminProjectsHead),
            SetGroup(
              children: [for (final p in stacks.projects) _ProjectRow(project: p, job: building[p.path])],
            ),
            SetFoot(l10n.adminProjectsFoot),
          ];
        },
      ),
    );
  }

  Future<void> _freeSpace(BuildContext context, WidgetRef ref, int bytes) async {
    final l10n = context.l10n;
    final sure = await showConfirm(
      context,
      title: l10n.adminFreeSpaceTitle(context.bytes(bytes)),
      body: l10n.adminFreeSpaceBody,
      confirmLabel: l10n.adminFreeSpace,
      destructive: true,
      confirmKey: const Key('free-space-confirm'),
    );
    if (!sure || !context.mounted) return;
    await runAdminWrite(context, ref, (c) => c.freeSpace());
  }
}

class _ProjectRow extends ConsumerWidget {
  const _ProjectRow({required this.project, this.job});

  final StackProject project;

  /// Its job that runs now, if one does: a tap opens its sheet.
  final AdminJob? job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final running = job;
    final state = running != null
        ? 'building'
        : project.orphan
        ? 'orphan'
        : !project.trusted
        ? 'waiting'
        : project.built
        ? 'ready'
        : 'notBuilt';
    final row = SetRow(
      key: Key('stack-${project.path}'),
      label: project.path,
      detail: [?project.recipe, if (project.agentActive) l10n.adminAgentHere].join(' · '),
      leading: running != null
          ? JobRing(job: running, size: 22)
          : Icon(
              project.waitsForTrust ? Icons.shield_outlined : Icons.layers_rounded,
              size: 22,
              color: project.waitsForTrust ? c.attention : c.textMuted,
            ),
      trailing: Text(
        l10n.adminProjectState(state),
        style: SbTheme.mono(
          fontSize: 12,
          height: 16 / 12,
          color: state == 'waiting' ? c.attention : (state == 'ready' ? c.success : c.textDim),
        ),
      ),
      onTap: running != null
          ? () => unawaited(showJobSheet(context, running.id))
          : project.waitsForTrust
          ? () => unawaited(trustProject(context, ref, project.path))
          : null,
    );
    if (!project.trusted || project.orphan || running != null) return row;
    return SwipeRow(
      background: c.surfaceRaised,
      fullSwipeLeading: false,
      fullSwipeTrailing: true,
      trailing: [
        SwipeAction(
          key: Key('stack-build-${project.path}'),
          label: l10n.adminBuildAgain,
          icon: Icons.construction_rounded,
          onTap: (_) => unawaited(runAdminWrite(context, ref, (c) => c.stack(project.path, StackAction.build))),
        ),
      ],
      child: row,
    );
  }
}
