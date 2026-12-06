import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/application/link_actions.dart';
import '../../common/presentation/screen_anchor.dart';
import '../../common/presentation/two_pane.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/domain/sysop_home.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/agent_facts.dart';
import '../domain/agent_card.dart';
import 'rename_sheet.dart';
import 'swipe_actions.dart';

/// Opens an agent's Lens: what a tap on it does, on the rail, in Sessions and in the conversation (ux §4). From home's
/// list on a tablet it opens on the right ([openDetail]).
void openLens(BuildContext context, AgentCard agent) => openDetail(context, Routes.lens(agent.agentId));

/// Points the sysop at [agent], or clears it when it is the one pointed at ([pointedId]).
void togglePoint(WidgetRef ref, AgentCard agent, {String? pointedId}) =>
    ref.read(pointedAgentProvider.notifier).toggle(agent.agentId, current: pointedId);

/// What can be done to an agent, in the order its context sheet offers them (Close, destructive, last).
enum AgentAction { point, open, rename, interrupt, files, copyPath, copyBranch, sharePath, park, close }

void _say(ScaffoldMessengerState? messenger, String text) => messenger
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

/// One entry of the context sheet: what it says, and why it cannot be used now (null when it can).
typedef _Entry = ({AgentAction action, String label, IconData icon, String? unable, String? line});

/// An entry with no line beneath it but its reason, when it cannot be used.
_Entry _entry(AgentAction action, String label, IconData icon, {String? unable}) =>
    (action: action, label: label, icon: icon, unable: unable, line: null);

/// The entries for [agent]: [unable] says why what needs the box cannot be used now; [facts], where it runs.
List<_Entry> _entries(
  BuildContext context,
  AgentCard agent, {
  required Unable? unable,
  required AgentFacts? facts,
  String? pointedId,
  required bool inLens,
  bool files = false,
  bool park = false,
}) {
  final l10n = context.l10n;
  final why = unable == null ? null : context.unableWords(unable);
  final ios = isCupertino(context);
  return [
    _entry(
      AgentAction.point,
      pointedId == agent.agentId ? l10n.quickUnpoint : l10n.quickPoint,
      Icons.my_location_rounded,
    ),
    if (!inLens) _entry(AgentAction.open, l10n.quickOpen, Icons.open_in_full_rounded),
    _entry(AgentAction.rename, l10n.agentActionRename, Icons.edit_rounded, unable: why),
    _entry(AgentAction.interrupt, l10n.agentActionInterrupt, Icons.pan_tool_rounded, unable: why),
    if (facts != null) ...[
      // Its folder in the folder browser (M20), when the box serves its files.
      if (files) _entry(AgentAction.files, l10n.lensFiles, Icons.folder_open_rounded),
      _entry(AgentAction.copyPath, l10n.linkCopyPath, Icons.content_copy_rounded),
      if (facts.branch != null) _entry(AgentAction.copyBranch, l10n.agentActionCopyBranch, Icons.alt_route_rounded),
      _entry(AgentAction.sharePath, l10n.linkSharePath, ios ? Icons.ios_share_rounded : Icons.share_rounded),
    ],
    if (park && !agent.isShell)
      (
        action: AgentAction.park,
        label: l10n.parkAction,
        icon: Icons.local_parking_rounded,
        unable: why,
        line: l10n.parkActionLine,
      ),
    _entry(AgentAction.close, l10n.agentActionClose, Icons.close_rounded, unable: why),
  ];
}

/// The actions on [agent] (§0.5: a long press opens a context sheet): a haptic, then a sheet titled with its sprite
/// and name: Point the sysop, Open (not from its own Lens, [inLens]), Rename, Interrupt, Files, Copy path, Copy branch, Share
/// path, and Close, destructive, last. What needs the box says why it cannot be used now. With an [anchor] on a wide
/// screen (a tablet), an anchored menu at it instead.
Future<void> showAgentActions(
  BuildContext context,
  WidgetRef ref,
  AgentCard agent, {
  String? pointedId,
  bool inLens = false,
  Rect? anchor,
}) async {
  unawaited(HapticFeedback.mediumImpact());
  final AgentAction? chosen;
  if (anchor != null && MediaQuery.sizeOf(context).width >= 600) {
    chosen = await _showMenu(context, ref, agent, anchor, pointedId: pointedId, inLens: inLens);
  } else {
    chosen = await showSbSheet<AgentAction>(
      context,
      builder: (sheet, _) => Consumer(
        builder: (sheet, ref, _) => ScreenAnchor(
          ScreenIds.agentActionsSheet,
          child: _ActionsSheet(
            agent: agent,
            entries: _entries(
              sheet,
              agent,
              unable: ref.watch(unableProvider),
              facts: ref.watch(agentFactsProvider(agent.agentId)),
              pointedId: pointedId,
              inLens: inLens,
              files: ref.watch(canViewFilesProvider),
              park: ref.watch(canParkProvider),
            ),
          ),
        ),
      ),
    );
  }
  if (chosen == null || !context.mounted) return;
  await runAgentAction(context, ref, agent, chosen, pointedId: pointedId, origin: anchor);
}

Future<AgentAction?> _showMenu(
  BuildContext context,
  WidgetRef ref,
  AgentCard agent,
  Rect anchor, {
  String? pointedId,
  required bool inLens,
}) {
  final c = SbColors.of(context);
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final entries = _entries(
    context,
    agent,
    unable: ref.read(unableProvider),
    facts: ref.read(agentFactsProvider(agent.agentId)),
    pointedId: pointedId,
    inLens: inLens,
    files: ref.read(canViewFilesProvider),
    park: ref.read(canParkProvider),
  );
  return showMenu<AgentAction>(
    context: context,
    position: RelativeRect.fromRect(anchor, Offset.zero & overlay.size),
    color: c.surfaceRaised,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    items: [
      for (final e in entries) ...[
        if (e.action == AgentAction.close) const PopupMenuDivider(),
        PopupMenuItem<AgentAction>(
          key: Key('agent-action-${e.action.name}'),
          value: e.action,
          enabled: e.unable == null,
          child: _EntryRow(entry: e, dense: true),
        ),
      ],
    ],
  );
}

/// Does [action] to [agent], from its sheet, its menu or a swipe. [origin] anchors the share sheet on a tablet.
Future<void> runAgentAction(
  BuildContext context,
  WidgetRef ref,
  AgentCard agent,
  AgentAction action, {
  String? pointedId,
  Rect? origin,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final facts = ref.read(agentFactsProvider(agent.agentId));
  switch (action) {
    case AgentAction.point:
      togglePoint(ref, agent, pointedId: pointedId);
    case AgentAction.open:
      openLens(context, agent);
    case AgentAction.rename:
      final failed = await showRenameSheet(context, agent);
      if (failed != null && context.mounted) _say(messenger, context.failureWords(failed.kind));
    case AgentAction.interrupt:
      await interruptAgent(context, ref, agent);
    case AgentAction.files:
      if (facts == null) return;
      unawaited(context.push(Routes.filesBrowseAt(facts.cwd, agentId: agent.agentId)));
    case AgentAction.copyPath || AgentAction.copyBranch:
      final text = action == AgentAction.copyPath ? facts?.cwd : facts?.branch;
      if (text == null) return;
      await ref.read(linkActionsProvider).copy(text);
      _say(messenger, l10n.linkCopied);
    case AgentAction.sharePath:
      if (facts == null) return;
      await ref.read(linkActionsProvider).share(facts.cwd, origin: origin);
    case AgentAction.park:
      await parkAgent(context, ref, agent);
    case AgentAction.close:
      await closeAgent(context, ref, agent);
  }
}

/// Interrupts [agent] (its Escape, as the Studio's): no confirm, as nothing is lost; a haptic and a word.
Future<void> interruptAgent(BuildContext context, WidgetRef ref, AgentCard agent) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final words = context.failureWords;
  try {
    await ref.read(sysopCommandsProvider).interruptAgent(agent.agentId);
    unawaited(HapticFeedback.mediumImpact());
    _say(messenger, l10n.agentInterrupted(agent.title));
  } on CommandFailure catch (f) {
    _say(messenger, words(f.kind));
  }
}

/// Closes [agent] after the platform's destructive confirm, which says what becomes of its work: stopped mid-task when
/// it works; its session parked, or its worktree kept as pending, when there is one. Nothing is sent when cancelled.
Future<void> closeAgent(BuildContext context, WidgetRef ref, AgentCard agent) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final words = context.failureWords;
  final facts = ref.read(agentFactsProvider(agent.agentId));
  final branch = facts?.worktreeBranch ?? '';
  final body = [
    if (facts?.working ?? agent.isBusy) l10n.agentCloseWorking,
    switch (facts?.closeOutcome ?? CloseOutcome.ends) {
      CloseOutcome.parked => l10n.agentCloseParked,
      CloseOutcome.parkedWithWorktree => l10n.agentCloseParkedWorktree(branch),
      CloseOutcome.worktreePending => l10n.agentClosePending(branch),
      CloseOutcome.ends => l10n.agentCloseEnds,
    },
  ].join('\n\n');
  final sure = await showConfirm(
    context,
    key: const Key('agent-close-confirm'),
    confirmKey: const Key('agent-close-yes'),
    title: l10n.agentCloseTitle(agent.title),
    body: body,
    confirmLabel: l10n.agentActionClose,
    destructive: true,
  );
  if (!sure) return;
  try {
    await ref.read(sysopCommandsProvider).closeAgent(agent.agentId);
    unawaited(HapticFeedback.heavyImpact());
    _say(messenger, l10n.agentClosed(agent.title));
  } on CommandFailure catch (f) {
    _say(messenger, words(f.kind));
  }
}

/// Parks [agent]: its terminal closes and its conversation is kept, to wake later. A working agent asks first (it stops
/// mid-task); an idle one parks at once, with an Undo that wakes it again. A haptic marks it done.
Future<void> parkAgent(BuildContext context, WidgetRef ref, AgentCard agent) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final words = context.failureWords;
  final working = ref.read(agentFactsProvider(agent.agentId))?.working ?? agent.isBusy;
  if (working) {
    final sure = await showConfirm(
      context,
      key: const Key('agent-park-confirm'),
      confirmKey: const Key('agent-park-yes'),
      title: l10n.parkConfirmTitle(agent.title),
      body: l10n.parkConfirmBody,
      confirmLabel: l10n.parkAction,
    );
    if (!sure) return;
  }
  final commands = ref.read(sysopCommandsProvider);
  final haptics = ref.read(hapticsProvider);
  try {
    final pinId = await commands.parkAgent(agent.agentId);
    haptics.medium();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('agent-parked'),
          content: Text(l10n.parkDone(agent.title)),
          duration: const Duration(seconds: 5),
          action: working || pinId == null
              ? null
              : SnackBarAction(
                  key: const Key('agent-park-undo'),
                  label: l10n.parkUndo,
                  onPressed: () async {
                    try {
                      await commands.wakeParked(pinId);
                      haptics.light();
                    } on CommandFailure catch (f) {
                      _say(messenger, words(f.kind));
                    }
                  },
                ),
        ),
      );
  } on CommandFailure catch (f) {
    _say(messenger, words(f.kind));
  }
}

/// An agent's row with its swipe actions (as in Mail): from the start edge, Point the sysop; from the end, Interrupt,
/// Park (when the box parks on request) and Close, a full swipe being Close (with its confirm). Screen readers get them
/// as custom actions.
class AgentSwipeActions extends ConsumerWidget {
  const AgentSwipeActions({super.key, required this.agent, required this.child, this.pointedId});

  final AgentCard agent;
  final String? pointedId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final live = ref.watch(unableProvider) == null;
    final canPark = ref.watch(canParkProvider) && !agent.isShell;
    final pointed = pointedId == agent.agentId;
    return SwipeActions(
      key: Key('swipe-${agent.agentId}'),
      borderRadius: BorderRadius.circular(16),
      leading: [
        SwipeAction(
          key: Key('swipe-point-${agent.agentId}'),
          label: pointed ? l10n.agentSwipeUnpoint : l10n.agentSwipePoint,
          semanticLabel: l10n.pointAt, // the card's own Point action, so a screen reader hears it once
          icon: pointed ? Icons.location_disabled_rounded : Icons.my_location_rounded,
          color: c.accent,
          onPressed: () => togglePoint(ref, agent, pointedId: pointedId),
        ),
      ],
      trailing: [
        if (live) ...[
          SwipeAction(
            key: Key('swipe-interrupt-${agent.agentId}'),
            label: l10n.agentActionInterrupt,
            icon: Icons.pan_tool_rounded,
            color: c.warning,
            onPressed: () => unawaited(interruptAgent(context, ref, agent)),
          ),
          if (canPark)
            SwipeAction(
              key: Key('swipe-park-${agent.agentId}'),
              label: l10n.parkAction,
              icon: Icons.local_parking_rounded,
              color: c.accentStrong,
              onPressed: () => unawaited(parkAgent(context, ref, agent)),
            ),
          SwipeAction(
            key: Key('swipe-close-${agent.agentId}'),
            label: l10n.agentActionClose,
            icon: Icons.close_rounded,
            color: c.danger,
            onPressed: () => unawaited(closeAgent(context, ref, agent)),
          ),
        ],
      ],
      child: child,
    );
  }
}

/// The context sheet: the agent's sprite and name as its title, then the actions as a grouped list, Close in a group
/// of its own at the foot (as an action sheet's destructive item).
class _ActionsSheet extends StatelessWidget {
  const _ActionsSheet({required this.agent, required this.entries});

  final AgentCard agent;
  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final main = entries.where((e) => e.action != AgentAction.close).toList();
    final close = entries.where((e) => e.action == AgentAction.close);
    Widget group(Iterable<_Entry> rows) => Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in rows.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 48),
                child: Container(height: 1, color: c.separator),
              ),
            _SheetRow(entry: e),
          ],
        ],
      ),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          key: const Key('agent-actions'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SbSprite(agent.sprite, size: 16),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      agent.title, // mono 13 · 700, as a row's name
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.mono(fontSize: 13, height: 16 / 13, fontWeight: FontWeight.w700, color: c.text),
                    ),
                  ),
                ],
              ),
            ),
            group(main),
            if (close.isNotEmpty) ...[const SizedBox(height: 12), group(close)],
          ],
        ),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) => InkWell(
    key: Key('agent-action-${entry.action.name}'),
    onTap: entry.unable == null ? () => Navigator.of(context).pop(entry.action) : null,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: _EntryRow(entry: entry),
      ),
    ),
  );
}

/// An entry's icon, word and (when it cannot be used) the reason beneath, dimmed; Close in red.
class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, this.dense = false});

  final _Entry entry;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final enabled = entry.unable == null;
    final destructive = entry.action == AgentAction.close;
    final line = entry.unable ?? entry.line;
    final tone = !enabled
        ? c.textDim
        : destructive
        ? c.danger
        : c.text;
    // `agent-action.copyPath`: the same anchor in the sheet and in a tablet's menu, for the walk and UI automation.
    return Semantics(
      identifier: 'agent-action.${entry.action.name}',
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Icon(entry.icon, size: 20, color: enabled ? (destructive ? c.danger : c.accent) : c.textDim),
          ),
          SizedBox(width: dense ? 12 : 14),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.label,
                  style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: tone),
                ),
                if (line != null)
                  Text(
                    line,
                    style: SbTheme.sans(fontSize: 12, height: 16 / 12, color: c.textDim),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
