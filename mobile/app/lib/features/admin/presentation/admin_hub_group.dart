import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';
import '../application/admin_provider.dart';
import '../domain/admin.dart';
import 'admin_words.dart';
import 'job_sheet.dart';

/// The Box hub's administration group (M56): the jobs that run now, each with its ring (a tap opens its sheet), then
/// Stacks, Packages, Addons and Local models, each with its state as the value, and Restart the box in red. On a box
/// that could, but did not give this phone administration at pairing, one row says so and how to allow it. Nothing on
/// a box without administration. [served] says whether the app answers a path (a row whose screen is absent is hidden).
class AdminHubGroup extends ConsumerWidget {
  const AdminHubGroup({super.key, required this.served});

  final bool Function(String path) served;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    switch (ref.watch(adminAccessProvider)) {
      case AdminAccess.absent:
        return const SizedBox.shrink();
      case AdminAccess.notAllowed:
        return Column(
          key: const Key('hub-admin'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SetHead(l10n.adminHead),
            SetGroup(
              children: [
                SetRow(
                  key: const Key('hub-admin-not-allowed'),
                  label: l10n.adminNotAllowedRow,
                  leading: _Tile(Icons.admin_panel_settings_rounded, c.textMuted),
                  value: l10n.adminNotAllowedValue,
                ),
              ],
            ),
            SetFoot(l10n.adminNotAllowedFoot),
          ],
        );
      case AdminAccess.allowed:
        break;
    }

    final jobs = ref.watch(adminJobsProvider).where((j) => j.running).toList();
    final stacks = ref.watch(adminStacksProvider).value;
    final packages = ref.watch(adminPackagesProvider).value;
    final addons = ref.watch(adminAddonsProvider).value;
    final models = ref.watch(adminModelsProvider).value;
    final waiting = ref.watch(trustRequestsProvider).length;

    return Column(
      key: const Key('hub-admin'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.adminHead),
        if (jobs.isNotEmpty) ...[
          SetGroup(
            children: [
              for (final job in jobs)
                SetRow(
                  key: Key('hub-job-${job.id}'),
                  label: context.jobTitle(job),
                  detail: job.progress,
                  leading: JobRing(job: job, size: 30),
                  semanticsLabel: '${context.jobTitle(job)}, ${context.jobState(job)}',
                  onTap: () => unawaited(showJobSheet(context, job.id)),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        SetGroup(
          children: [
            if (served(Routes.adminStacks))
              SetRow(
                key: const Key('hub-stacks'),
                label: l10n.adminStacks,
                leading: _Tile(Icons.layers_rounded, c.accent),
                value: stacks == null
                    ? null
                    : waiting > 0
                    ? l10n.adminStacksWaiting(waiting)
                    : l10n.adminProjectsCount(stacks.projects.length),
                trailing: waiting > 0 ? _Badge(l10n.adminStacksWaiting(waiting)) : null,
                trailingWords: true,
                onTap: () => context.push(Routes.adminStacks),
              ),
            if (served(Routes.adminPackages))
              SetRow(
                key: const Key('hub-packages'),
                label: l10n.adminPackages,
                leading: _Tile(Icons.inventory_2_rounded, c.warning),
                value: packages == null ? null : l10n.adminPackagesCount(packages.installed.length),
                onTap: () => context.push(Routes.adminPackages),
              ),
            if (served(Routes.adminAddons))
              SetRow(
                key: const Key('hub-addons'),
                label: l10n.adminAddons,
                leading: _Tile(Icons.extension_rounded, c.success),
                value: addons == null ? null : l10n.adminAddonsOn(addons.where((a) => a.installed).length),
                onTap: () => context.push(Routes.adminAddons),
              ),
            if (served(Routes.adminModels))
              SetRow(
                key: const Key('hub-models'),
                label: l10n.adminModels,
                leading: _Tile(Icons.memory_rounded, c.attention),
                value: models == null
                    ? null
                    : models.loaded == null
                    ? l10n.adminNoModelLoaded
                    : l10n.adminModelLoadedValue(models.loaded!.id),
                onTap: () => context.push(Routes.adminModels),
              ),
          ],
        ),
        if (served(Routes.adminRestart)) ...[
          const SizedBox(height: 12),
          SetGroup(
            children: [
              SetRow(
                key: const Key('hub-restart'),
                label: l10n.adminRestart,
                labelColor: c.danger,
                leading: _Tile(Icons.restart_alt_rounded, c.danger),
                chevron: false,
                onTap: () => unawaited(confirmRestart(context, ref)),
              ),
            ],
          ),
        ],
        SetFoot(l10n.adminFoot),
      ],
    );
  }
}

/// Restart the box: a destructive confirm, the step-up, then the reconnecting screen, which comes back by itself.
Future<void> confirmRestart(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final sure = await showConfirm(
    context,
    title: l10n.adminRestartTitle,
    body: l10n.adminRestartBody,
    confirmLabel: l10n.adminRestartConfirm,
    destructive: true,
    confirmKey: const Key('restart-confirm'),
  );
  if (!sure || !context.mounted) return;
  final commands = ref.read(adminCommandsProvider);
  if (!await commands.stepUp(reason: l10n.adminStepUpReason)) return;
  if (!context.mounted) return;
  unawaited(context.push(Routes.adminRestart));
}

/// A row's icon on its tinted square, as the hub draws them.
class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.color);

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
      child: Icon(icon, size: 19, color: color),
    ),
  );
}

/// A count that wants the person: on its attention pill.
class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      margin: const EdgeInsets.only(left: 12),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.attentionBg, borderRadius: BorderRadius.circular(99)),
      child: Text(
        text,
        maxLines: 1,
        style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, fontWeight: FontWeight.w700, color: c.attention),
      ),
    );
  }
}
