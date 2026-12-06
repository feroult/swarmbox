import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../application/worktree_provider.dart';
import '../domain/worktree_view.dart';

/// The push of [worktreeId]'s repository, in a sheet: its steps (the hook, the send, pushed) each with its state, how
/// long it has run, and the output's tail. Dismissing it (Hide, a swipe down) leaves the push running; how it ends is
/// said then, by a local notification when the app is in the background.
Future<void> showPushSheet(BuildContext context, String worktreeId) =>
    showSbSheet<void>(context, builder: (sheet, _) => _PushSheet(worktreeId: worktreeId));

enum _StepState { waiting, running, done, failed }

class _PushSheet extends ConsumerWidget {
  const _PushSheet({required this.worktreeId});

  final String worktreeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final push = ref.watch(worktreePushProvider(worktreeId));
    if (push == null) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator.adaptive()));
    final upstream = push.upstream ?? 'origin';
    final failed = push.outcome == PushOutcome.failed || push.outcome == PushOutcome.unknown;
    final pushed = push.outcome == PushOutcome.pushed;
    // Where the failure happened: the step that was running.
    final failedAtHook = failed && push.step == PushStep.hook;
    final hookState = switch (push) {
      _ when failedAtHook => _StepState.failed,
      PushView(running: true, step: PushStep.hook) => _StepState.running,
      _ => _StepState.done,
    };
    final sendState = switch (push) {
      _ when failedAtHook => _StepState.waiting,
      _ when failed => _StepState.failed,
      PushView(running: true, step: PushStep.hook) => _StepState.waiting,
      PushView(running: true) => _StepState.running,
      _ => _StepState.done,
    };
    final lines = push.output.trimRight().split('\n');
    final tail = lines.length > 14 ? lines.sublist(lines.length - 14) : lines;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          key: const Key('wt-push-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.wtPushTitle(push.branch, upstream),
                      style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
                    ),
                  ),
                ),
                Text(
                  l10n.wtPushElapsed(push.elapsed.inSeconds),
                  style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: c.textDim),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (push.hook != null) _Step(state: hookState, text: l10n.wtPushStepHook(push.hook!)),
            _Step(state: sendState, text: l10n.wtPushStepSend(upstream)),
            _Step(
              state: pushed ? _StepState.done : (failed ? _StepState.failed : _StepState.waiting),
              text: failed ? l10n.wtPushFailed : l10n.wtPushStepDone(push.commits ?? 0),
            ),
            if (failed && (push.error ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                push.error!.trim(),
                key: const Key('wt-push-error'),
                style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.danger),
              ),
            ],
            if (push.output.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                l10n.wtPushOutput,
                style: SbTheme.mono(fontSize: 10.5, height: 14 / 10.5, color: c.textDim).copyWith(letterSpacing: 1.05),
              ),
              const SizedBox(height: 6),
              Container(
                key: const Key('wt-push-output'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(12)),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    tail.join('\n'),
                    style: SbTheme.mono(fontSize: 11.5, height: 17 / 11.5, color: c.textMuted),
                  ),
                ),
              ),
            ],
            if (push.running) ...[
              const SizedBox(height: 12),
              Text(
                l10n.wtPushBackground,
                style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('wt-push-close'),
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: push.running ? c.quiet : c.accentStrong,
                foregroundColor: push.running ? c.text : c.onAccentStrong,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
                elevation: 0,
              ),
              child: Text(push.running ? l10n.wtPushHide : l10n.wtPushDone),
            ),
          ],
        ),
      ),
    );
  }
}

/// One step of the push: a spinner while it runs, a check when done, a cross when it failed, a hollow dot before.
class _Step extends StatelessWidget {
  const _Step({required this.state, required this.text});

  final _StepState state;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final Widget mark = switch (state) {
      _StepState.running => SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
      ),
      _StepState.done => Icon(Icons.check_circle_rounded, size: 20, color: c.success),
      _StepState.failed => Icon(Icons.cancel_rounded, size: 20, color: c.danger),
      _StepState.waiting => Icon(Icons.radio_button_unchecked_rounded, size: 20, color: c.textDim),
    };
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            SizedBox(width: 24, child: Center(child: mark)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: SbTheme.sans(
                  fontSize: 15,
                  height: 20 / 15,
                  fontWeight: state == _StepState.running ? FontWeight.w600 : FontWeight.w400,
                  color: state == _StepState.waiting ? c.textDim : c.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
