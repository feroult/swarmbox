import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../application/sessions_provider.dart';
import '../domain/agent_card.dart';
import '../domain/sessions.dart';
import 'agent_words.dart';

enum _Filter { all, agents, shells }

/// 05 · Sessions (design.css `.list-head`, `.filters`, `.groups`): every tab of the box as the Studio's sidebar
/// groups it, agents by repository, then the shells, then the parked sessions. A tap points, a double tap opens.
class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(sessionsProvider);
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final pointed = sessions?.pointed;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Head(sessions: sessions),
            if (sessions != null) ...[
              _Filters(sessions: sessions, selected: _filter, onSelect: (f) => setState(() => _filter = f)),
              Expanded(
                child: _Body(sessions: sessions, filter: _filter),
              ),
              SbDock(
                placeholder: l10n.dockTell, // the design's 05: Sessions has no Stop, and says Tell the sysop
                target: pointed == null ? null : SbTarget(sprite: pointed.sprite, name: pointed.title),
                onClearTarget: () => ref.read(pointedAgentProvider.notifier).clear(),
                speakLabel: l10n.speak,
                speakWithLabel: true,
              ),
            ] else
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l10n.sessionsEmpty, style: SbTheme.sans(fontSize: 15, color: c.textMuted)),
              ),
          ],
        ),
      ),
    );
  }
}

void _notYet(BuildContext context) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(context.l10n.notYet), duration: const Duration(seconds: 2)));

/// `.list-head`: Back, Sessions, the box and how many are busy, a new agent.
class _Head extends StatelessWidget {
  const _Head({required this.sessions});

  final Sessions? sessions;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            const BackToSysop(),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: l10n.sessionsTitle, // .name: mono 15/20 · 700
                      style: SbTheme.mono(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w700, color: c.text),
                    ),
                    if (sessions != null) ...[
                      TextSpan(
                        text: '  ${sessions!.boxName} · ',
                        style: SbTheme.mono(fontSize: 11, color: c.textDim),
                      ),
                      TextSpan(
                        text: l10n.sessionsBusy(sessions!.busy),
                        style: SbTheme.mono(fontSize: 11, color: c.accentBright),
                      ),
                    ],
                  ],
                ),
                key: const Key('sessions-title'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: l10n.newAgent,
              onPressed: () => _notYet(context),
              icon: SbIcon('plus', color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.filters`: All, Agents, Shells, with their counts; the chosen one underlined in the accent.
class _Filters extends StatelessWidget {
  const _Filters({required this.sessions, required this.selected, required this.onSelect});

  final Sessions sessions;
  final _Filter selected;
  final ValueChanged<_Filter> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final counts = {
      _Filter.all: sessions.agentCount + sessions.shells.length,
      _Filter.agents: sessions.agentCount,
      _Filter.shells: sessions.shells.length,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.separator)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final f in _Filter.values) ...[
              InkWell(
                key: Key('filter-${f.name}'),
                onTap: () => onSelect(f),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: f == selected ? c.accent : const Color(0x00000000), width: 2),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text.rich(
                    TextSpan(
                      style: SbTheme.mono(fontSize: 12, color: f == selected ? c.text : c.textDim),
                      children: [
                        TextSpan(text: context.l10n.filter(f.name)),
                        TextSpan(
                          text: '  ${counts[f]}',
                          style: TextStyle(color: (f == selected ? c.text : c.textDim).withValues(alpha: 0.8)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
            ],
          ],
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.sessions, required this.filter});

  final Sessions sessions;
  final _Filter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pointedId = sessions.pointed?.agentId;
    void point(AgentCard a) => ref.read(pointedAgentProvider.notifier).toggle(a.agentId, current: pointedId);
    void open(AgentCard a) => context.push(Routes.lens(a.agentId));
    return ListView(
      key: const Key('sessions'),
      padding: const EdgeInsets.only(bottom: 8),
      children: [
        if (filter != _Filter.shells)
          for (final g in sessions.groups) ...[
            _GroupHead(group: g),
            for (final (i, r) in g.rows.indexed)
              _AgentRow(
                row: r,
                pointed: r.card.agentId == pointedId,
                hairline: i > 0,
                onPoint: () => point(r.card),
                onOpen: () => open(r.card),
              ),
            for (final w in g.worktrees) _WorktreeRowView(row: w),
          ],
        if (filter != _Filter.agents && sessions.shells.isNotEmpty) ...[
          _PlainHead(label: l10n.groupShells, count: sessions.shells.length),
          for (final (i, s) in sessions.shells.indexed)
            _ShellRow(card: s, hairline: i > 0, onPoint: () => point(s), onOpen: () => open(s)),
        ],
        if (filter == _Filter.all && sessions.parked.isNotEmpty) ...[
          _PlainHead(label: l10n.groupParked, count: sessions.parked.length),
          for (final (i, p) in sessions.parked.indexed) _ParkedRowView(row: p, hairline: i > 0),
        ],
      ],
    );
  }
}

/// `.group-h`: the repository in its accent, then its context, commits to push, changes, worktrees, and +.
class _GroupHead extends StatelessWidget {
  const _GroupHead({required this.group});

  final SessionGroup group;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final stat = SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim);
    final stats = <Widget>[
      if (group.context != null)
        _Stat(
          icon: 'book-sm',
          color: switch (group.context!) {
            RepoContextMark.ready => c.success,
            RepoContextMark.writing => c.accentBright,
            RepoContextMark.stuck || RepoContextMark.failed => c.warning,
          },
          text: group.context == RepoContextMark.ready
              ? (group.contextAge == null ? '' : _age(context, group.contextAge!))
              : l10n.repoContext(group.context!.name),
          style: stat,
        ),
      if ((group.ahead ?? 0) > 0) Text('↑${group.ahead}', style: stat.copyWith(color: c.success)),
      if ((group.uncommitted ?? 0) > 0) Text('● ${group.uncommitted}', style: stat.copyWith(color: c.warning)),
      if (group.worktreeCount > 0)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: group.worktrees.isNotEmpty ? c.warning : c.success,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            SbIcon('branch-sm', size: 12, color: c.textDim),
            const SizedBox(width: 4),
            Text('${group.worktreeCount}', style: stat),
          ],
        ),
      GestureDetector(
        onTap: () => _notYet(context),
        child: SbIcon('plus-sm', size: 12, color: c.textMuted),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 28),
        child: Row(
          children: [
            SbIcon(group.git ? 'branch-sm' : 'folder-sm', size: 12, color: groupAccent(group.accent)),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Text(
                group.name, // .group-h b: mono 12 · 700
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.mono(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: c.text),
              ),
            ),
            const SizedBox(width: 12),
            // The name up to 2/5, the facts to the right in the rest: on one line, as the design, unless text is large.
            Flexible(
              flex: 3,
              fit: FlexFit.tight,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: stats,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _age(BuildContext context, Duration d) {
    final l10n = context.l10n;
    if (d.inMinutes < 1) return l10n.age('now', 0);
    if (d.inHours < 1) return l10n.age('m', d.inMinutes);
    if (d.inDays < 1) return l10n.age('h', d.inHours);
    return l10n.age('d', d.inDays);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.color, required this.text, required this.style});

  final String icon;
  final Color color;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SbIcon(icon, size: 12, color: color),
      if (text.isNotEmpty) ...[const SizedBox(width: 4), Text(text, style: style.copyWith(color: color))],
    ],
  );
}

/// SHELLS, PARKED: a plain group's head.
class _PlainHead extends StatelessWidget {
  const _PlainHead({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Text(
            label,
            style: SbTheme.mono(fontSize: 12, fontWeight: FontWeight.w700, color: c.textMuted),
          ),
          const SizedBox(width: 8),
          Text('$count', style: SbTheme.mono(fontSize: 12, color: c.textDim)),
        ],
      ),
    );
  }
}

/// A hairline between rows, from the text's start (design.css `.arow + .arow::before`).
class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 60, right: 16),
    child: Divider(height: 1, thickness: 1, color: SbColors.of(context).separator),
  );
}

/// `.arow`: the sprite, then the name, its agent and its state; its message; its branch, context and tab.
class _AgentRow extends StatelessWidget {
  const _AgentRow({
    required this.row,
    required this.pointed,
    required this.hairline,
    required this.onPoint,
    required this.onOpen,
  });

  final SessionRow row;
  final bool pointed;
  final bool hairline;
  final VoidCallback onPoint;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final card = row.card;
    final tone = switch (card.status) {
      AgentStatus.blocked => c.warning,
      AgentStatus.working => c.accentBright,
      AgentStatus.done => c.success,
      _ => c.textDim,
    };
    final contextText = row.context == null ? '' : l10n.rowContext(row.context!.name);
    final l3 = SbTheme.mono(fontSize: 10.5, height: 14 / 10.5, color: c.textDim);
    return _Pointable(
      key: Key('row-${card.agentId}'),
      semanticsLabel: card.semanticsLabel(context),
      pointed: pointed,
      onPoint: onPoint,
      onOpen: onOpen,
      child: Column(
        children: [
          if (hairline && !pointed) const _Hairline(),
          Container(
            color: pointed ? c.accentBg : null,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 2), child: SbSprite(card.sprite)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The state keeps its width; the name and its agent take the rest (a name ellipsed first).
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Flexible(
                                  flex: 3,
                                  child: Text(
                                    card.title, // .nm: mono 13 · 700
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w700, color: c.text),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    card.kindName, // .tag
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SbStateDot(card.dot),
                          const SizedBox(width: 6),
                          Text(card.statusText(context), style: SbTheme.mono(fontSize: 11, color: tone)), // .s
                        ],
                      ),
                      const SizedBox(height: 2),
                      // .l2: mono 11.5/16; the sysop's summary in its colour, dimmed when stale.
                      Opacity(
                        opacity: card.summary?.stale ?? false ? 0.55 : 1,
                        child: Text.rich(
                          TextSpan(
                            text: row.detail,
                            children: [
                              if (card.summary?.stale ?? false)
                                TextSpan(
                                  text: ' · ${l10n.summaryStale}',
                                  style: TextStyle(color: c.textDim),
                                ),
                            ],
                          ),
                          key: Key('row-line-${card.agentId}'),
                          maxLines: card.summary == null ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: card.noteTone.color(c)),
                        ),
                      ),
                      const SizedBox(height: 2),
                      // The tab keeps its width; the branch and the context take the rest.
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                if (row.inWorktree) ...[
                                  SbIcon('branch-sm', size: 11, color: c.textDim),
                                  const SizedBox(width: 6),
                                ],
                                if (card.branch != null)
                                  Flexible(
                                    child: Text(card.branch!, maxLines: 1, overflow: TextOverflow.ellipsis, style: l3),
                                  ),
                                if (row.context != null) ...[
                                  Text('  ·  ', style: l3.copyWith(color: c.textDim.withValues(alpha: 0.6))),
                                  SbIcon(
                                    'book-sm',
                                    size: 11,
                                    color: row.context == RowContext.ready ? c.success : c.warning,
                                  ),
                                  if (contextText.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(contextText, maxLines: 1, overflow: TextOverflow.ellipsis, style: l3),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(l10n.tabIndex(card.index), style: l3),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `.wrow`: a worktree that waits, and merge.
class _WorktreeRowView extends StatelessWidget {
  const _WorktreeRowView({required this.row});

  final WorktreeRow row;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final style = SbTheme.mono(fontSize: 11.5, color: c.textDim);
    return Column(
      children: [
        const _Hairline(),
        SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Center(child: SbIcon('branch-sm', size: 12, color: c.textDim)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.l10n.worktreeWaits(row.branch, row.base, row.ahead),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                if (row.canMerge)
                  GestureDetector(
                    onTap: () => _notYet(context),
                    child: Text(
                      context.l10n.merge,
                      style: style.copyWith(fontWeight: FontWeight.w700, color: c.accentBright),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// `.srow`: a shell, its folder or what it runs, its tab.
class _ShellRow extends StatelessWidget {
  const _ShellRow({required this.card, required this.hairline, required this.onPoint, required this.onOpen});

  final AgentCard card;
  final bool hairline;
  final VoidCallback onPoint;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final working = card.status == AgentStatus.working;
    return _Pointable(
      key: Key('row-${card.agentId}'),
      semanticsLabel: card.semanticsLabel(context),
      pointed: false,
      onPoint: onPoint,
      onOpen: onOpen,
      child: Column(
        children: [
          if (hairline) const _Hairline(),
          SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  SbSprite(card.sprite),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: card.title,
                            style: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w700, color: c.text),
                          ),
                          TextSpan(
                            text: '  ${card.message ?? ''}',
                            style: SbTheme.mono(fontSize: 11, color: working ? c.accentBright : c.textDim),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(context.l10n.tabIndex(card.index), style: SbTheme.mono(fontSize: 10.5, color: c.textDim)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.srow.parked`: a session to wake.
class _ParkedRowView extends StatelessWidget {
  const _ParkedRowView({required this.row, required this.hairline});

  final ParkedRow row;
  final bool hairline;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Column(
      children: [
        if (hairline) const _Hairline(),
        SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Opacity(opacity: 0.5, child: SbSprite(row.sprite)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: row.title,
                          style: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w700, color: c.textMuted),
                        ),
                        TextSpan(
                          text: '  ${context.l10n.parkedPlace(row.place, row.continues ? 'yes' : 'no')}',
                          style: SbTheme.mono(fontSize: 11, color: c.textDim),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                GestureDetector(
                  onTap: () => _notYet(context),
                  child: Text(
                    context.l10n.wake,
                    style: SbTheme.mono(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.accentBright),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A row that points on a tap and opens on a double tap, like the rail's tiles, named for a screen reader.
class _Pointable extends StatelessWidget {
  const _Pointable({
    super.key,
    required this.semanticsLabel,
    required this.pointed,
    required this.onPoint,
    required this.onOpen,
    required this.child,
  });

  final String semanticsLabel;
  final bool pointed;
  final VoidCallback onPoint;
  final VoidCallback onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reader = MediaQuery.accessibleNavigationOf(context);
    final l10n = context.l10n;
    return Semantics(
      container: true,
      button: true,
      selected: pointed,
      label: semanticsLabel,
      onTap: reader ? onOpen : onPoint,
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.pointAt): onPoint,
        CustomSemanticsAction(label: l10n.open): onOpen,
      },
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: reader ? onOpen : onPoint,
          onDoubleTap: reader ? null : onOpen,
          child: child,
        ),
      ),
    );
  }
}
