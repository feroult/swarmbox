import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/presentation/set_list.dart';
import '../domain/worktree_view.dart';

/// How the person chose to merge: as one commit ([squash]), and removing the worktree after ([clean]).
final class MergeChoice {
  const MergeChoice({required this.squash, required this.clean});

  final bool squash;
  final bool clean;
}

/// The merge's options, in a sheet: what goes in, Squash and Close & remove (as the Studio's defaults: no squash,
/// remove after), and Merge. Null when it was dismissed. Close & remove is off, and cannot be turned on, while the
/// worktree has files not committed: removing it would lose them.
Future<MergeChoice?> showMergeSheet(BuildContext context, WorktreeView view) =>
    showSbSheet<MergeChoice>(context, builder: (sheet, _) => _MergeSheet(view: view));

class _MergeSheet extends StatefulWidget {
  const _MergeSheet({required this.view});

  final WorktreeView view;

  @override
  State<_MergeSheet> createState() => _MergeSheetState();
}

class _MergeSheetState extends State<_MergeSheet> {
  bool _squash = false;
  late bool _clean = widget.view.uncommitted == 0;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final view = widget.view;
    final dirty = view.uncommitted > 0;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          key: const Key('wt-merge-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Semantics(
                header: true,
                child: Text(
                  l10n.wtMergeSheetTitle(view.name, view.base),
                  style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                l10n.wtMergeSummary(view.ahead, view.filesTotal),
                style: SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.textDim),
              ),
            ),
            const SizedBox(height: 16),
            SetGroup(
              children: [
                SetRow(
                  label: l10n.wtSquash,
                  detail: l10n.wtSquashHint(view.base),
                  trailing: adaptiveSwitch(
                    key: const Key('wt-squash'),
                    value: _squash,
                    onChanged: (on) {
                      HapticFeedback.selectionClick();
                      setState(() => _squash = on);
                    },
                  ),
                ),
                SetRow(
                  label: l10n.wtCloseRemove,
                  detail: dirty ? l10n.wtCloseRemoveDirty : l10n.wtCloseRemoveHint,
                  trailing: adaptiveSwitch(
                    key: const Key('wt-clean'),
                    value: _clean,
                    onChanged: dirty
                        ? null
                        : (on) {
                            HapticFeedback.selectionClick();
                            setState(() => _clean = on);
                          },
                  ),
                ),
              ],
            ),
            if (dirty) SetFoot(l10n.wtUncommittedNote(view.uncommitted)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Semantics(
                container: true,
                identifier: 'merge-sheet.merge',
                child: FilledButton.icon(
                  key: const Key('wt-merge-go'),
                  onPressed: () => Navigator.of(context).pop(MergeChoice(squash: _squash, clean: _clean)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: c.accentStrong,
                    foregroundColor: c.onAccentStrong,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    textStyle: SbTheme.sans(fontSize: 16, fontWeight: FontWeight.w600),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.merge_rounded, size: 20),
                  label: Text(l10n.wtMergeButton),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
