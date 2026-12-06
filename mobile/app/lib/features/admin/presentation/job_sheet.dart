import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../sysop/application/commands.dart' show CommandFailure;
import '../../sysop/presentation/command_words.dart';
import '../application/admin_provider.dart';
import '../domain/admin.dart';
import 'admin_words.dart';

/// Runs an administration write the native way: the step-up first (the platform's biometric; elsewhere [confirm], or
/// the explicit tap that asked for it), then [write]. A job that runs opens its progress sheet; one that already ended
/// says so in a snackbar; a refusal says why. A destructive write is confirmed by its screen before this is called.
Future<AdminJob?> runAdminWrite(
  BuildContext context,
  WidgetRef ref,
  Future<AdminJob> Function(AdminCommands commands) write, {
  Future<bool> Function()? confirm,
}) async {
  final commands = ref.read(adminCommandsProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  if (!await commands.stepUp(reason: l10n.adminStepUpReason, confirm: confirm)) return null;
  try {
    final job = await write(commands);
    if (!context.mounted) return job;
    if (job.running) {
      unawaited(showJobSheet(context, job.id));
    } else {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.adminJobDoneSnack(context.jobTitle(job)))));
    }
    return job;
  } on CommandFailure catch (f) {
    if (context.mounted) {
      ref.read(hapticsProvider).heavy();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind))));
    }
    return null;
  }
}

/// Opens job [jobId]'s progress sheet: its phases, its latest line and the end of its log, live. Swiped down or closed,
/// the job keeps running on the box (the Box hub shows it with its ring); Cancel asks a destructive confirm first.
Future<void> showJobSheet(BuildContext context, String jobId) => showSbSheet<void>(
  context,
  detents: const [0.62, 1.0],
  header: _JobHeader(jobId: jobId),
  builder: (_, scroll) => _JobBody(jobId: jobId, scroll: scroll),
);

AdminJob? _watch(WidgetRef ref, String id) =>
    ref.watch(adminJobsProvider.select((jobs) => jobs.where((j) => j.id == id).firstOrNull));

class _JobHeader extends ConsumerWidget {
  const _JobHeader({required this.jobId});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final job = _watch(ref, jobId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 8, 10),
          child: Row(
            children: [
              if (job != null) ...[JobRing(job: job, size: 26), const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      job == null ? '' : context.jobTitle(job),
                      key: const Key('job-title'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.sans(
                        fontSize: 15.5,
                        height: 21 / 15.5,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                    if (job != null)
                      Text(
                        context.jobState(job),
                        key: const Key('job-state'),
                        style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: _stateColor(c, job.state)),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.l10n.adminJobClose,
                onPressed: () => Navigator.of(context).pop(),
                icon: SbIcon('x', size: 16, color: c.textMuted),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: c.separator),
      ],
    );
  }
}

Color _stateColor(SbColors c, AdminJobState state) => switch (state) {
  AdminJobState.running => c.accent,
  AdminJobState.ok => c.success,
  AdminJobState.failed => c.danger,
  AdminJobState.cancelled => c.textMuted,
};

class _JobBody extends ConsumerWidget {
  const _JobBody({required this.jobId, this.scroll});

  final String jobId;
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final job = _watch(ref, jobId);
    if (job == null) return const SizedBox.shrink();
    final head = SbTheme.mono(fontSize: 10.5, height: 14 / 10.5, color: c.textDim).copyWith(letterSpacing: 1.05);
    return SafeArea(
      key: const Key('job-sheet'),
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
              children: [
                if (job.phases.isNotEmpty) ...[
                  Semantics(header: true, child: Text(l10n.adminJobPhases, style: head)),
                  const SizedBox(height: 6),
                  for (final p in job.phases) _PhaseRow(phase: p),
                  const SizedBox(height: 14),
                ],
                if (job.progress != null && job.running) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      job.progress!,
                      key: const Key('job-progress'),
                      style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.text),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (job.logTail.trim().isNotEmpty) ...[
                  Semantics(header: true, child: Text(l10n.adminJobLog, style: head)),
                  const SizedBox(height: 6),
                  Container(
                    key: const Key('job-log'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(12)),
                    child: SelectableText(
                      _tail(job.logTail),
                      style: SbTheme.mono(fontSize: 11.5, height: 17 / 11.5, color: c.textMuted),
                    ),
                  ),
                ],
                if (job.running) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.adminJobBackgroundNote,
                    style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                  ),
                ],
              ],
            ),
          ),
          // The sheet's actions sit at the bottom, under the thumb.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: [
                if (job.running && job.cancellable) ...[
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('job-cancel'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: c.danger,
                        side: BorderSide(color: c.danger.withValues(alpha: 0.5)),
                      ),
                      onPressed: () => unawaited(_cancel(context, ref, job)),
                      child: Text(l10n.adminJobCancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton(
                    key: const Key('job-hide'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(job.running ? l10n.adminJobBackground : l10n.adminJobClose),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The last lines of the log: what a phone shows of it.
  static String _tail(String log) {
    final lines = log.trimRight().split('\n');
    return lines.length <= 14 ? lines.join('\n') : lines.sublist(lines.length - 14).join('\n');
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, AdminJob job) async {
    final l10n = context.l10n;
    final sure = await showConfirm(
      context,
      title: l10n.adminJobCancelTitle,
      body: l10n.adminJobCancelBody,
      confirmLabel: l10n.adminJobCancel,
      cancelLabel: l10n.adminJobKeepRunning,
      destructive: true,
      confirmKey: const Key('job-cancel-confirm'),
    );
    if (!sure || !context.mounted) return;
    await runAdminWrite(context, ref, (c) => c.cancel(job.id));
  }
}

class _PhaseRow extends StatelessWidget {
  const _PhaseRow({required this.phase});

  final AdminPhase phase;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final name = phase.name.isEmpty ? phase.name : '${phase.name[0].toUpperCase()}${phase.name.substring(1)}';
    final icon = switch (phase.state) {
      AdminPhaseState.ok => Icon(Icons.check_circle_rounded, size: 20, color: c.success),
      AdminPhaseState.failed => Icon(Icons.cancel_rounded, size: 20, color: c.danger),
      AdminPhaseState.pending => Icon(Icons.radio_button_unchecked_rounded, size: 20, color: c.textDim),
      AdminPhaseState.running => SizedBox(
        width: 20,
        height: 20,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: CircularProgressIndicator(strokeWidth: 2.2, color: c.accent),
        ),
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          ExcludeSemantics(child: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              style: SbTheme.sans(
                fontSize: 14.5,
                height: 20 / 14.5,
                fontWeight: phase.state == AdminPhaseState.running ? FontWeight.w600 : FontWeight.w400,
                color: phase.state == AdminPhaseState.pending ? c.textMuted : c.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A job's progress ring: how many of its phases are done (spinning when it cannot count), a check or a cross once it
/// ended.
class JobRing extends StatelessWidget {
  const JobRing({super.key, required this.job, this.size = 24});

  final AdminJob job;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final Widget ring = switch (job.state) {
      AdminJobState.running => CircularProgressIndicator(
        value: job.fraction == null || job.fraction == 0 ? null : job.fraction,
        strokeWidth: 2.6,
        color: c.accent,
        backgroundColor: c.accent.withValues(alpha: 0.18),
      ),
      AdminJobState.ok => Icon(Icons.check_circle_rounded, size: size, color: c.success),
      AdminJobState.failed => Icon(Icons.error_rounded, size: size, color: c.danger),
      AdminJobState.cancelled => Icon(Icons.cancel_rounded, size: size, color: c.textMuted),
    };
    return ExcludeSemantics(
      child: SizedBox(
        key: const Key('job-ring'),
        width: size,
        height: size,
        child: Padding(padding: EdgeInsets.all(job.running ? 2 : 0), child: ring),
      ),
    );
  }
}
