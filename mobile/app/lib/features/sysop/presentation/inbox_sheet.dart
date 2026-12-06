import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../activity/application/activity_provider.dart';
import '../../admin/application/admin_provider.dart';
import '../../admin/presentation/trust_request_block.dart';
import '../../agents/domain/agent_card.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../agents/presentation/agent_words.dart';
import '../../common/presentation/screen_anchor.dart';
import 'held_action.dart';
import 'question_block.dart';

/// Opens the quiet Inbox bottom sheet: pending approvals, open Sysop questions, and agents waiting on you. It opens at
/// half the screen and pulls up to all of it (its title bar and the list at its top drag it); down below half, it
/// closes.
Future<void> showInboxSheet(BuildContext context) => showSbSheet<void>(
  context,
  detents: const [0.55, 1.0],
  header: const _InboxHeader(),
  builder: (_, scroll) => ScreenAnchor(ScreenIds.inboxSheet, child: _InboxSheet(scroll: scroll)),
);

/// The Inbox's title bar, under the sheet's handle: the title and a close button, over a separator.
class _InboxHeader extends StatelessWidget {
  const _InboxHeader();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.inboxNeedsYouTitle,
                  style: SbTheme.sans(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.text),
                ),
              ),
              MergeSemantics(
                child: Semantics(
                  button: true,
                  label: MaterialLocalizations.of(context).closeButtonLabel,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: SbIcon('x', size: 16, color: c.textMuted),
                  ),
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: c.separator),
      ],
    );
  }
}

class _InboxSheet extends ConsumerWidget {
  const _InboxSheet({this.scroll});

  /// The sheet's controller: the list drags the sheet at its top.
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final activity = ref.watch(activityProvider);
    final trust = ref.watch(trustRequestsProvider).length;
    final sysopAsks = activity == null ? 0 : activity.held.length + activity.questions.length;
    final agentsAsk = activity?.agents.length ?? 0;
    final hasItems = sysopAsks > 0 || agentsAsk > 0 || trust > 0;

    return SafeArea(
      key: const Key('inbox-sheet'),
      top: false,
      child: !hasItems
          ? ListView(
              controller: scroll,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.inboxAllClear,
                      style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w700, color: c.success),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.inboxAllClearSub,
                      textAlign: TextAlign.center,
                      style: SbTheme.sans(fontSize: 13.5, color: c.textMuted),
                    ),
                  ],
                ),
              ],
            )
          : ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              children: [
                // Grouped by who asks: the sysop (what it holds for you, what it wants to know), then the agents
                // (each blocked on its own dialog, answered in its Lens), then the box's projects.
                if (sysopAsks > 0) ...[
                  _SectionHeader(key: const Key('inbox-sysop-asks'), title: l10n.inboxSysopAsks, sprite: 'sysop'),
                  for (final h in activity!.held) ...[HeldActionBlock(held: h), const SizedBox(height: 12)],
                  for (final q in activity.questions) ...[QuestionBlock(question: q), const SizedBox(height: 12)],
                ],
                if (agentsAsk > 0) ...[
                  _SectionHeader(key: const Key('inbox-agents-ask'), title: l10n.inboxAgentsAsk),
                  for (final (agent, _) in activity!.agents) ...[_AgentAsks(agent: agent), const SizedBox(height: 8)],
                ],
                if (trust > 0) ...[
                  _SectionHeader(key: const Key('inbox-projects-ask'), title: l10n.inboxProjectsAsk),
                  const TrustRequests(),
                ],
              ],
            ),
    );
  }
}

/// A section of the Inbox, named for who asks: the sysop's sprite beside its name; agents bring their own.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({super.key, required this.title, this.sprite});

  final String title;
  final String? sprite;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 14, 2, 10),
        child: Row(
          children: [
            if (sprite != null) ...[SbSpriteWell(sprite: sprite!, size: 28, spriteSize: 16), const SizedBox(width: 10)],
            Expanded(
              child: Text(
                title,
                style: SbTheme.sans(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: c.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An agent blocked on its own dialog: its sprite, who, what it wants; a tap opens its Lens, where it is answered.
class _AgentAsks extends StatelessWidget {
  const _AgentAsks({required this.agent});

  final AgentCard agent;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      button: true,
      hint: context.l10n.inboxOpenLens,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).pop();
          openLens(context, agent);
        },
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.warning.withValues(alpha: 0.35)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SbSpriteWell(sprite: agent.sprite, size: 44, dot: agent.dot),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            agent.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.sans(
                              fontSize: 14.5,
                              height: 20 / 14.5,
                              fontWeight: FontWeight.w600,
                              color: c.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          agent.statusText(context),
                          style: SbTheme.mono(fontSize: 11, fontWeight: FontWeight.w600, color: c.warning),
                        ),
                      ],
                    ),
                    if (agent.line != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        agent.line!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: SbTheme.sans(fontSize: 12.5, height: 18 / 12.5, color: c.textMuted),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              SbIcon('chev-right', size: 14, color: c.textDim),
            ],
          ),
        ),
      ),
    );
  }
}
