import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/agent_card.dart';
import '../domain/sessions.dart';
import 'agent_words.dart';
import 'swipe_actions.dart';

/// The one thing a worktree row offers besides opening it: Merge (its commits into the base, clean), Resolve (a merge
/// would conflict), or nothing (files not committed, or nothing to merge: its screen says what to do).
enum WorktreeRowAction { merge, resolve, none }

/// What [w]'s row offers, from where its work stands.
WorktreeRowAction worktreeRowAction(WorktreeRow w) {
  final kind = w.work?.kind;
  if (kind == WorkKind.conflict) return WorktreeRowAction.resolve;
  if (kind == WorkKind.changed) return WorktreeRowAction.none;
  return w.ahead > 0 && w.canMerge ? WorktreeRowAction.merge : WorktreeRowAction.none;
}

/// A worktree waiting on home, as a list row: its branch → base, where its work stands in words with an icon, and one
/// trailing action that fits it (Merge, or Resolve in the conflict colour). A tap on the row opens the worktree
/// ([onOpen], null where the box does not serve its screen); the same action is a swipe from the end edge and a
/// screen reader's custom action.
class WorktreeHomeRow extends StatelessWidget {
  const WorktreeHomeRow({
    super.key,
    required this.worktree,
    required this.onMerge,
    required this.onResolve,
    this.onOpen,
  });

  final WorktreeRow worktree;
  final VoidCallback? onOpen;
  final VoidCallback onMerge;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final w = worktree;
    final action = worktreeRowAction(w);
    final radius = BorderRadius.circular(12);
    final conflict = action == WorktreeRowAction.resolve;

    final Widget state = switch (w.work) {
      final work? => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SbStateIcon(work.stateIcon, size: 14),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              work.text(context),
              key: Key('work-${w.worktreeId}'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: SbStateIcon.toneOf(c, work.stateIcon)),
            ),
          ),
        ],
      ),
      null => Text(
        l10n.worktreeRowCommits(w.ahead),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
      ),
    };

    final Widget? button = switch (action) {
      WorktreeRowAction.none => null,
      WorktreeRowAction.merge || WorktreeRowAction.resolve => TextButton.icon(
        key: Key(conflict ? 'resolve-${w.worktreeId}' : 'merge-${w.worktreeId}'),
        onPressed: conflict ? onResolve : onMerge,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          backgroundColor: conflict ? c.dangerBg : c.accentBg,
          foregroundColor: conflict ? c.danger : c.accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        icon: Icon(conflict ? Icons.auto_fix_high_rounded : Icons.merge_rounded, size: 18),
        label: Text(
          conflict ? l10n.worktreeRowResolve : l10n.worktreeRowMerge,
          style: SbTheme.sans(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    };

    // The words: what a tap on the row opens (a node of their own, beside the action's, never around it).
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.branchToBase(w.branch, w.base),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: SbTheme.mono(fontSize: 12.5, height: 18 / 12.5, color: c.text),
        ),
        const SizedBox(height: 2),
        state,
      ],
    );
    final open = onOpen;
    final Widget line = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: EdgeInsets.fromLTRB(14, 8, open == null ? 10 : 6, 8),
      child: Row(
        children: [
          SbIcon('branch-sm', size: 14, color: c.textDim),
          const SizedBox(width: 10),
          Expanded(
            child: open == null
                ? words
                : Semantics(
                    container: true,
                    button: true,
                    identifier: 'worktree-row.${w.worktreeId}',
                    hint: l10n.wtOpenHint,
                    onTap: open,
                    child: IgnorePointer(child: words), // a tap falls through to the row's ink below
                  ),
          ),
          if (button != null) ...[
            const SizedBox(width: 8),
            // Swiped rows are one node for a screen reader (its tap opens the row): the action is its custom action.
            if (open != null) ExcludeSemantics(child: button) else button,
          ],
          if (open != null) ...[
            const SizedBox(width: 2),
            IgnorePointer(
              child: ExcludeSemantics(child: SbIcon('chev-right', size: 16, color: c.textDim)),
            ),
          ],
        ],
      ),
    );
    // The whole row is the tap that opens it, with its ripple, under the line; the action sits on top of it.
    final Widget row = open == null
        ? line
        : Stack(
            children: [
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    key: Key('worktree-${w.worktreeId}'),
                    borderRadius: radius,
                    excludeFromSemantics: true,
                    onTap: open,
                  ),
                ),
              ),
              line,
            ],
          );
    final framed = DecoratedBox(
      decoration: BoxDecoration(
        color: c.background, // opaque: a swipe's actions show only beside it
        borderRadius: radius,
        border: Border.all(color: conflict ? c.danger.withValues(alpha: 0.45) : c.separatorStrong),
      ),
      child: row,
    );
    if (action == WorktreeRowAction.none) return framed;
    return SwipeActions(
      key: Key('swipe-wt-${w.worktreeId}'),
      borderRadius: radius,
      trailing: [
        if (conflict)
          SwipeAction(
            key: Key('swipe-resolve-${w.worktreeId}'),
            label: l10n.worktreeRowResolve,
            semanticLabel: l10n.wtResolveSysop,
            icon: Icons.auto_fix_high_rounded,
            color: c.danger,
            onPressed: onResolve,
          )
        else
          SwipeAction(
            key: Key('swipe-merge-${w.worktreeId}'),
            label: l10n.worktreeRowMerge,
            semanticLabel: l10n.wtMergeInto(w.base),
            icon: Icons.merge_rounded,
            color: c.accentStrong,
            onPressed: onMerge,
          ),
      ],
      child: framed,
    );
  }
}
