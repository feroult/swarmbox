import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../agent_detail/application/lens_provider.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/command_words.dart';
import '../domain/agent_card.dart';

/// What the stuck sheet offers: a look first, then the gentle push, a second opinion, and the interrupt, destructive and
/// apart.
enum StuckAction { open, nudge, ask, interrupt }

/// Why a card says `stuck?`, and the ways out (M72): the box's note, then Open terminal, Nudge (an Enter), Ask the
/// sysop to look, and Interrupt (after the platform's destructive confirm). The same sheet from the Lens's status strip
/// and from the home card's "Why it may be stuck". What needs the box says why it cannot be used now.
Future<void> showStuckSheet(BuildContext context, AgentCard card) async {
  unawaited(HapticFeedback.selectionClick());
  final chosen = await showSbSheet<StuckAction>(context, builder: (sheet, _) => _StuckSheet(card: card));
  if (chosen == null || !context.mounted) return;
  await runStuckAction(context, ProviderScope.containerOf(context, listen: false), card, chosen);
}

/// Does [action] for the stuck [card]; what was sent is said in a snack bar, and a refusal in the box's words.
Future<void> runStuckAction(
  BuildContext context,
  ProviderContainer container,
  AgentCard card,
  StuckAction action,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final words = context.failureWords;
  final commands = container.read(sysopCommandsProvider);
  void say(String text) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  Future<void> run(Future<void> Function() send, String done) async {
    try {
      await send();
      unawaited(HapticFeedback.mediumImpact());
      say(done);
    } on CommandFailure catch (f) {
      say(words(f.kind));
    }
  }

  switch (action) {
    case StuckAction.open:
      unawaited(context.push(Routes.terminal(card.agentId)));
    case StuckAction.nudge:
      await run(() => commands.send(card.agentId, input: true, text: '{Enter}'), l10n.stuckNudged(card.title));
    case StuckAction.ask:
      await run(
        () => commands.sendGoal(l10n.stuckAskGoal(card.title), agentHint: card.agentId),
        l10n.stuckAsked(card.title),
      );
    case StuckAction.interrupt:
      final sure = await showConfirm(
        context,
        key: const Key('stuck-interrupt-confirm'),
        confirmKey: const Key('stuck-interrupt-yes'),
        title: l10n.stuckInterruptTitle(card.title),
        body: l10n.stuckInterruptBody,
        confirmLabel: l10n.agentActionInterrupt,
        destructive: true,
      );
      if (!sure || !context.mounted) return;
      await run(() => commands.interruptAgent(card.agentId), l10n.agentInterrupted(card.title));
  }
}

class _StuckSheet extends ConsumerWidget {
  const _StuckSheet({required this.card});

  final AgentCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final silent = ref.watch(elapsedProvider(card.since)) ?? Duration.zero;
    final unable = ref.watch(unableProvider);
    final why = unable == null ? null : context.unableWords(unable);
    Widget group(List<Widget> rows) => Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 48),
                child: Container(height: 1, color: c.separator),
              ),
            r,
          ],
        ],
      ),
    );
    return SafeArea(
      key: const Key('stuck-sheet'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  const SbStateIcon(SbState.stuck, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.cardStuckTitle,
                        style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                card.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                l10n.cardStuckBody(silent.inMinutes),
                key: const Key('stuck-note'),
                style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
              ),
            ),
            const SizedBox(height: 16),
            group([
              _Row(
                action: StuckAction.open,
                icon: Icons.terminal_rounded,
                label: l10n.stuckOpen,
                line: l10n.stuckOpenLine,
              ),
              _Row(
                action: StuckAction.nudge,
                icon: Icons.keyboard_return_rounded,
                label: l10n.stuckNudge,
                line: why ?? l10n.stuckNudgeLine,
                enabled: why == null,
              ),
              _Row(
                action: StuckAction.ask,
                icon: Icons.support_agent_rounded,
                label: l10n.stuckAsk,
                line: why ?? l10n.stuckAskLine,
                enabled: why == null,
              ),
            ]),
            const SizedBox(height: 12),
            group([
              _Row(
                action: StuckAction.interrupt,
                icon: Icons.pan_tool_rounded,
                label: l10n.agentActionInterrupt,
                line: why ?? l10n.stuckInterruptLine,
                enabled: why == null,
                destructive: true,
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// One way out: its icon, word and a line saying what it does (or why it cannot now, dimmed); Interrupt in red.
class _Row extends StatelessWidget {
  const _Row({
    required this.action,
    required this.icon,
    required this.label,
    required this.line,
    this.enabled = true,
    this.destructive = false,
  });

  final StuckAction action;
  final IconData icon;
  final String label;
  final String line;
  final bool enabled;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final tone = !enabled ? c.textDim : (destructive ? c.danger : c.text);
    return InkWell(
      key: Key('stuck-${action.name}'),
      onTap: enabled ? () => Navigator.of(context).pop(action) : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: !enabled ? c.textDim : (destructive ? c.danger : c.accent)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: tone),
                    ),
                    Text(
                      line,
                      style: SbTheme.sans(fontSize: 12.5, height: 17 / 12.5, color: c.textDim),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
