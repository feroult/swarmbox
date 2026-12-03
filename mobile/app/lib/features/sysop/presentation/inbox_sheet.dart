import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../activity/application/activity_provider.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../agents/presentation/agent_words.dart';
import 'held_action.dart';
import 'question_block.dart';

/// Opens the quiet Inbox bottom sheet: pending approvals, open Sysop questions, and agents waiting on you.
Future<void> showInboxSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: SbColors.of(context).surface,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (_) => const _InboxSheet(),
);

class _InboxSheet extends ConsumerWidget {
  const _InboxSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final activity = ref.watch(activityProvider);
    final hasItems = activity != null && activity.needsYouCount > 0;

    return SafeArea(
      key: const Key('inbox-sheet'),
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.78),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: c.textDim.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.inboxNeedsYouTitle,
                      style: SbTheme.sans(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.text),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: SbIcon('x', size: 16, color: c.textMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: c.separator),
            Flexible(
              child: !hasItems
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                      child: Column(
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
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      children: [
                        for (final h in activity.held) ...[HeldActionBlock(held: h), const SizedBox(height: 12)],
                        for (final q in activity.questions) ...[QuestionBlock(question: q), const SizedBox(height: 12)],
                        for (final (agent, _) in activity.agents) ...[
                          InkWell(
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
                                              style: SbTheme.mono(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: c.warning,
                                              ),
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
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
