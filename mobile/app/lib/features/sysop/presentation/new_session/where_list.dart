import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../../core/feedback/haptics.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../agents/application/sessions_provider.dart';
import '../../../agents/domain/sessions.dart';
import '../../../common/presentation/set_list.dart';
import '../../../files/domain/file_doc.dart';
import '../../application/new_session.dart';
import 'draft.dart';
import 'folder_pick.dart';
import 'new_folder.dart';

/// New session › Where, pushed: the places used last from this device, the box's repositories (a repository's parts a
/// level further, through the button at its row's end), the home folder, Another folder…, which browses the box's
/// folders to pick one, and New folder… (1.18), a folder the box makes when the session starts. A tap chooses and goes
/// back to the form.
class NewSessionWhereList extends ConsumerWidget {
  const NewSessionWhereList({super.key, required this.draft});

  final NewSessionDraft draft;

  void _choose(BuildContext context, WidgetRef ref, String cwd) {
    ref.read(hapticsProvider).selection();
    draft.choosePlace(cwd);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final groups = ref.watch(sessionsProvider)?.groups ?? const <SessionGroup>[];
    final recent = ref.watch(newSessionMemoryProvider).value?.recent ?? const <String>[];
    final canBrowse = ref.watch(newSessionCanBrowseProvider);
    final canMake = ref.watch(newSessionCanMakeFolderProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NewSessionBar(title: l10n.newSessionWhere),
        Expanded(
          child: ListenableBuilder(
            listenable: draft,
            builder: (context, _) => ListView(
              key: const Key('new-session-where-list'),
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (recent.isNotEmpty) ...[
                  SetHead(l10n.newSessionRecent, first: true),
                  SetGroup(
                    children: [
                      for (final (i, cwd) in recent.indexed)
                        _PlaceRow(
                          key: Key('new-session-recent-$i'),
                          icon: Icons.history_rounded,
                          label: placeName(cwd, groups),
                          detail: cwd,
                          chosen: !draft.newFolder && draft.cwd == cwd,
                          onTap: () => _choose(context, ref, cwd),
                        ),
                    ],
                  ),
                ],
                if (groups.isNotEmpty) ...[
                  SetHead(l10n.newSessionRepositories, first: recent.isEmpty),
                  SetGroup(
                    children: [
                      for (final g in groups)
                        _PlaceRow(
                          key: Key('new-session-repo-${g.name}'),
                          icon: g.git ? Icons.source_outlined : Icons.folder_outlined,
                          label: g.name,
                          detail: groupOf(draft.cwd, groups) == g && draft.cwd != g.path ? draft.cwd : g.path,
                          chosen: !draft.newFolder && groupOf(draft.cwd, groups) == g,
                          onTap: () => _choose(context, ref, g.path),
                          onParts: canBrowse
                              ? () => Navigator.of(context).push(
                                  newSessionRoute<void>(
                                    context,
                                    (_) => NewSessionParts(draft: draft, repo: g.name, path: g.path),
                                  ),
                                )
                              : null,
                          partsLabel: l10n.newSessionPartsOf(g.name),
                        ),
                    ],
                  ),
                ],
                SetHead(l10n.newSessionFolders, first: recent.isEmpty && groups.isEmpty),
                SetGroup(
                  children: [
                    _PlaceRow(
                      key: const Key('new-session-home'),
                      icon: Icons.home_outlined,
                      label: l10n.newSessionHome,
                      detail: '~',
                      chosen: !draft.newFolder && draft.cwd == '~',
                      onTap: () => _choose(context, ref, '~'),
                    ),
                    if (canBrowse)
                      SetRow(
                        key: const Key('new-session-another'),
                        leading: Icon(Icons.drive_folder_upload_outlined, size: 22, color: c.textMuted),
                        label: l10n.newSessionAnotherFolder,
                        onTap: () => Navigator.of(context).push(
                          newSessionRoute<void>(
                            context,
                            (_) => NewSessionFolderPick(path: '~', onPick: (cwd) => _choose(context, ref, cwd)),
                          ),
                        ),
                      ),
                    if (canMake)
                      SetRow(
                        key: const Key('new-session-new-folder'),
                        leading: Icon(
                          Icons.create_new_folder_outlined,
                          size: 22,
                          color: draft.newFolder ? c.accent : c.textMuted,
                        ),
                        label: l10n.newSessionNewFolder,
                        detail: draft.newFolder ? draft.cwd : null,
                        onTap: () => Navigator.of(context).push(
                          newSessionRoute<void>(
                            context,
                            (_) => NewSessionNewFolder(draft: draft),
                            name: newFolderRouteName,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A place of the Where list: its icon, its name and path, the check when chosen; [onParts], for a repository, the
/// button at its end that pushes its parts.
class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    super.key,
    required this.icon,
    required this.label,
    required this.detail,
    required this.chosen,
    required this.onTap,
    this.onParts,
    this.partsLabel,
  });

  final IconData icon;
  final String label;
  final String detail;
  final bool chosen;
  final VoidCallback onTap;
  final VoidCallback? onParts;
  final String? partsLabel;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final row = Semantics(
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      child: SetRow(
        leading: Icon(icon, size: 22, color: chosen ? c.accent : c.textMuted),
        label: label,
        detail: detail,
        chevron: false,
        trailing: NewSessionCheck(on: chosen),
        onTap: onTap,
      ),
    );
    if (onParts == null) return row;
    return Row(
      children: [
        Expanded(child: row),
        Container(width: 1, height: 28, color: c.separator),
        SizedBox(
          width: 52,
          height: 56,
          child: IconButton(
            key: Key('new-session-parts-$label'),
            tooltip: partsLabel,
            onPressed: onParts,
            icon: SbIcon('chev-right', color: c.textDim),
          ),
        ),
      ],
    );
  }
}

/// A repository's parts, pushed from Where: the repository as a whole, then its folders, each a place to start in
/// (with its own stack, when it has one). A tap chooses and goes back to the form.
class NewSessionParts extends ConsumerWidget {
  const NewSessionParts({super.key, required this.draft, required this.repo, required this.path});

  final NewSessionDraft draft;
  final String repo;
  final String path;

  void _choose(BuildContext context, WidgetRef ref, String cwd) {
    ref.read(hapticsProvider).selection();
    draft.choosePlace(cwd);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final parts = ref.watch(repoPartsProvider(path));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NewSessionBar(title: l10n.newSessionPartsOf(repo)),
        Expanded(
          child: ListView(
            key: const Key('new-session-parts-list'),
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: [
              SetGroup(
                children: [
                  _PlaceRow(
                    key: const Key('new-session-part-whole'),
                    icon: Icons.source_outlined,
                    label: l10n.newSessionWhole(repo),
                    detail: path,
                    chosen: draft.cwd == path,
                    onTap: () => _choose(context, ref, path),
                  ),
                ],
              ),
              SetHead(l10n.newSessionParts),
              switch (parts) {
                AsyncData(:final value) when value.isEmpty => SetGroup(
                  children: [SetRow(label: l10n.newSessionNoFolders, labelColor: c.textMuted)],
                ),
                AsyncData(:final value) => SetGroup(
                  children: [
                    for (final p in value)
                      _PlaceRow(
                        key: Key('new-session-part-${p.name}'),
                        icon: Icons.folder_outlined,
                        label: p.name,
                        detail: p.path,
                        chosen: draft.cwd == p.path,
                        onTap: () => _choose(context, ref, p.path),
                      ),
                  ],
                ),
                AsyncError(:final error) => SetGroup(
                  children: [
                    SetRow(
                      label: l10n.folderProblem(error is FileFailure ? error.problem.name : 'other'),
                      labelColor: c.textMuted,
                      trailing: TextButton(
                        onPressed: () => ref.invalidate(repoPartsProvider(path)),
                        child: Text(l10n.viewerRetry),
                      ),
                    ),
                  ],
                ),
                _ => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator.adaptive()),
                ),
              },
              SetFoot(l10n.newSessionPartsFoot),
            ],
          ),
        ),
      ],
    );
  }
}
