import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../../core/feedback/haptics.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../common/presentation/set_list.dart';
import '../../../files/application/folder_browser.dart';
import '../../../files/domain/file_doc.dart';
import '../../../files/domain/folder.dart';
import 'draft.dart';

/// Browse in pick mode, pushed from New session › Where › Another folder… (or New folder › In): the box's folder at
/// [path], only its folders (a tap pushes the one below, Back goes up), and at the bottom, in reach of the thumb, "Use
/// this folder" ([useLabel] when given), which gives [path] to [onPick].
class NewSessionFolderPick extends ConsumerWidget {
  const NewSessionFolderPick({super.key, required this.path, required this.onPick, this.useLabel});

  final String path;
  final ValueChanged<String> onPick;
  final String? useLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final folder = ref.watch(folderProvider(path));
    final shown = folder.value?.path ?? path;
    final name = shown == '~' ? l10n.newSessionPickTitle : shown.substring(shown.lastIndexOf('/') + 1);
    final Widget list = switch (folder) {
      AsyncData(:final value) => () {
        final folders = arrangeFolder(
          value.items,
          sort: FolderSort.name,
          showHidden: false,
        ).where((i) => i.isFolder).toList();
        return SetGroup(
          children: [
            if (folders.isEmpty) SetRow(label: l10n.newSessionNoFolders, labelColor: c.textMuted),
            for (final f in folders)
              SetRow(
                key: Key('new-session-pick-${f.name}'),
                leading: Icon(Icons.folder_outlined, size: 22, color: c.textMuted),
                label: f.name,
                onTap: () => Navigator.of(context).push(
                  newSessionRoute<void>(
                    context,
                    (_) => NewSessionFolderPick(path: f.path, onPick: onPick, useLabel: useLabel),
                  ),
                ),
              ),
          ],
        );
      }(),
      AsyncError(:final error) => SetGroup(
        children: [
          SetRow(
            label: l10n.folderProblem(error is FileFailure ? error.problem.name : 'other'),
            labelColor: c.textMuted,
            trailing: TextButton(onPressed: () => ref.invalidate(folderProvider(path)), child: Text(l10n.viewerRetry)),
          ),
        ],
      ),
      _ => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator.adaptive()),
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NewSessionBar(title: name),
        Expanded(
          child: ListView(
            key: const Key('new-session-pick-list'),
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(30, 0, 30, 10),
                child: Text(
                  shown,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim),
                ),
              ),
              list,
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              key: const Key('new-session-use-folder'),
              onPressed: folder.hasValue
                  ? () {
                      ref.read(hapticsProvider).selection();
                      onPick(shown);
                    }
                  : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: c.accentStrong,
                foregroundColor: c.onAccentStrong,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                useLabel ?? l10n.newSessionUseFolder,
                style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
