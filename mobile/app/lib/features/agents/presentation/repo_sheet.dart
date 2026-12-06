import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';
import '../../hub/application/box_hub_provider.dart';
import '../../sysop/application/commands.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/repo_context_provider.dart';
import '../domain/sessions.dart';

/// The sysop's context of [group] as its head and its sheet write it: `ready · 2h`, `writing`, `no answer`,
/// `failed`; null when the box says nothing of it.
String? repoContextWord(BuildContext context, SessionGroup group) {
  final mark = group.context;
  if (mark == null) return null;
  final age = group.contextAge == null ? '' : _shortAge(context, group.contextAge!);
  final word = context.l10n.repoHeadContext(mark.name, age);
  // Ready with no time known: the word alone, without its dangling separator.
  return age.isEmpty ? word.replaceAll(RegExp(r'\s*·\s*$'), '') : word;
}

/// What a screen reader says of a repository's head: one sentence of its name, its agents, its context, what is to
/// push and what is not committed.
String repoHeadSentence(BuildContext context, SessionGroup group) {
  final l10n = context.l10n;
  final parts = <String>[l10n.repoHeadAgents(group.rows.length)];
  final mark = group.context;
  if (mark != null) {
    parts.add(l10n.repoSpokenContext(mark.name));
    final age = group.contextAge;
    if (mark == RepoContextMark.ready && age != null) parts.add(_spokenAge(context, age));
  }
  if ((group.ahead ?? 0) > 0) parts.add(l10n.repoSpokenToPush(group.ahead!));
  if ((group.uncommitted ?? 0) > 0) parts.add(l10n.repoSpokenChanged(group.uncommitted!));
  return '${group.name}: ${parts.join(', ')}';
}

String _shortAge(BuildContext context, Duration d) {
  final l10n = context.l10n;
  if (d.inMinutes < 1) return l10n.age('now', 0);
  if (d.inHours < 1) return l10n.age('m', d.inMinutes);
  if (d.inDays < 1) return l10n.age('h', d.inHours);
  return l10n.age('d', d.inDays);
}

String _spokenAge(BuildContext context, Duration d) {
  final l10n = context.l10n;
  if (d.inMinutes < 1) return l10n.repoSpokenWrittenNow;
  if (d.inHours < 1) return l10n.repoSpokenWrittenMinutes(d.inMinutes);
  if (d.inDays < 1) return l10n.repoSpokenWrittenHours(d.inHours);
  return l10n.repoSpokenWrittenDays(d.inDays);
}

/// The sheet a tap on a repository's head opens (the Studio's repo popover, the native way): its main branch and its
/// context first, then what to do there — a new agent, its files, merging every worktree that waits through the
/// sysop. [onNewAgent] opens New agent in it, after the sheet has gone.
Future<void> showRepoSheet(
  BuildContext context,
  WidgetRef ref,
  SessionGroup group, {
  required VoidCallback onNewAgent,
}) => showSbSheet<void>(
  context,
  builder: (sheet, _) => _RepoSheet(
    group: group,
    onNewAgent: () {
      Navigator.of(sheet).pop();
      onNewAgent();
    },
    onBrowse: () {
      Navigator.of(sheet).pop();
      unawaited(context.push(repoBrowsePath(group)));
    },
    onMergeAll: () {
      Navigator.of(sheet).pop();
      unawaited(_mergeAll(context, ref, group));
    },
    onContext: () {
      Navigator.of(sheet).pop();
      unawaited(context.push(Routes.repoContext(group.folderId)));
    },
  ),
);

/// Where Browse files goes: the file browser (M20) at the repository's folder.
String repoBrowsePath(SessionGroup group) =>
    Uri(path: Routes.filesBrowse, queryParameters: {'path': group.path}).toString();

/// Asks the sysop to merge every worktree of [group] that waits, after a confirm that names them; then shows the
/// conversation, where it answers. (The box's own merge-all write replaces this with contract 1.10; this stays as the
/// way when the box lacks it.)
Future<void> _mergeAll(BuildContext context, WidgetRef ref, SessionGroup group) async {
  final l10n = context.l10n;
  final branches = group.worktrees.map((w) => w.branch).join(', ');
  final sure = await showConfirm(
    context,
    key: const Key('repo-merge-all-dialog'),
    title: l10n.repoMergeAllTitle(group.name),
    body: l10n.repoMergeAllBody(branches),
    confirmLabel: l10n.repoMergeAllConfirm,
    confirmKey: const Key('repo-merge-all-confirm'),
    cancelKey: const Key('repo-merge-all-cancel'),
  );
  if (!sure || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(sysopCommandsProvider).sendGoal(context.l10n.repoMergeAllGoal(group.name, branches));
    if (context.mounted) unawaited(context.push(Routes.sysopChat));
  } on CommandFailure catch (f) {
    if (!context.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
  }
}

class _RepoSheet extends ConsumerWidget {
  const _RepoSheet({
    required this.group,
    required this.onNewAgent,
    required this.onBrowse,
    required this.onMergeAll,
    required this.onContext,
  });

  final SessionGroup group;
  final VoidCallback onNewAgent;
  final VoidCallback onBrowse;
  final VoidCallback onMergeAll;

  /// Pushes the repository's context viewer (M89).
  final VoidCallback onContext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final router = GoRouter.of(context);
    // Browse files once the box serves files and this app has the browser (M20).
    final browse =
        ref.watch(boxHubProvider).files.isPresent &&
        router.configuration.findMatch(Uri.parse(repoBrowsePath(group))).isNotEmpty;
    // The context opens in its viewer once the box serves it (1.14 repos.context); a repository with none yet shows
    // the row too, so its first can be written from there.
    final ctxViewer = group.git && ref.watch(repoContextAvailableProvider);
    final ctxWord = repoContextWord(context, group) ?? (ctxViewer ? l10n.repoContextNone : null);
    final main = group.git && group.branch != null;
    return SafeArea(
      key: Key('repo-sheet-${group.name}'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Semantics(
                header: true,
                child: Text(
                  group.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.mono(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w700, color: c.text),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
              child: Text(
                group.path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
              ),
            ),
            if (main || ctxWord != null) ...[
              SetHead(l10n.repoSheetStatus),
              SetGroup(
                children: [
                  if (main) _MainRow(group: group),
                  if (ctxWord != null)
                    SetRow(
                      key: const Key('repo-sheet-context'),
                      label: l10n.repoSheetContext,
                      leading: _Tile(
                        Icons.menu_book_rounded,
                        group.context == null ? c.textDim : _contextColor(c, group.context!),
                      ),
                      value: ctxWord,
                      semanticsLabel: group.context == null
                          ? '${l10n.repoSheetContext}, ${l10n.repoContextNone}'
                          : '${l10n.repoSheetContext}, ${_contextSpoken(context, group)}',
                      onTap: ctxViewer ? onContext : null,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            SetGroup(
              children: [
                SetRow(
                  key: const Key('repo-sheet-new-agent'),
                  label: l10n.repoSheetNewAgent,
                  leading: _Tile(Icons.add_rounded, c.accent),
                  onTap: onNewAgent,
                ),
                if (browse)
                  SetRow(
                    key: const Key('repo-sheet-browse'),
                    label: l10n.repoSheetBrowse,
                    leading: _Tile(Icons.folder_rounded, c.warning),
                    onTap: onBrowse,
                  ),
                if (group.git && group.worktrees.isNotEmpty)
                  SetRow(
                    key: const Key('repo-sheet-merge-all'),
                    label: l10n.repoSheetMergeAll,
                    detail: l10n.repoSheetWaiting(group.worktrees.length),
                    leading: _Tile(Icons.merge_rounded, c.success),
                    onTap: onMergeAll,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _contextSpoken(BuildContext context, SessionGroup group) {
    final spoken = context.l10n.repoSpokenContext(group.context!.name);
    final age = group.contextAge;
    return group.context == RepoContextMark.ready && age != null ? '$spoken, ${_spokenAge(context, age)}' : spoken;
  }

  static Color _contextColor(SbColors c, RepoContextMark mark) => switch (mark) {
    RepoContextMark.ready => c.success,
    RepoContextMark.writing => c.accentBright,
    RepoContextMark.stuck || RepoContextMark.failed => c.warning,
  };
}

/// The main checkout: its branch over its upstream, and what is to push, to pull and not committed (or up to date).
class _MainRow extends StatelessWidget {
  const _MainRow({required this.group});

  final SessionGroup group;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final ahead = group.ahead ?? 0;
    final behind = group.behind ?? 0;
    final changed = group.uncommitted ?? 0;
    final shown = [
      if (ahead > 0) l10n.repoHeadToPush(ahead),
      if (behind > 0) l10n.repoSheetBehind(behind),
      if (changed > 0) l10n.repoHeadChanged(changed),
    ];
    final spoken = [
      if (ahead > 0) l10n.repoSpokenToPush(ahead),
      if (behind > 0) l10n.repoSpokenBehind(behind),
      if (changed > 0) l10n.repoSpokenChanged(changed),
    ];
    final upstream = group.upstream;
    final under = upstream == null ? l10n.repoSheetNoUpstream : l10n.repoSheetTracks(upstream);
    final status = shown.isEmpty ? l10n.repoSheetUpToDate : shown.join(' · ');
    return SetRow(
      key: const Key('repo-sheet-main'),
      label: group.branch!,
      detail: under,
      leading: _Tile(Icons.commit_rounded, shown.isEmpty ? c.success : c.warning),
      value: status,
      semanticsLabel: '${group.branch}, $under, ${spoken.isEmpty ? l10n.repoSheetUpToDate : spoken.join(', ')}',
    );
  }
}

/// A row's icon on its tinted square, as the Box hub and a phone's settings list draw them.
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
