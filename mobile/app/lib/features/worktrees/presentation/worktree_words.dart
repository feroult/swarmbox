import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../application/worktree_provider.dart';
import '../domain/worktree_view.dart';

/// Why a worktree command did not go through, in words: the box's refusal as the app says it, with the box's own words
/// after it when the app has none of its own for the code.
String worktreeFailureWords(BuildContext context, Object error) {
  final l10n = context.l10n;
  final f = error is WorktreeFailure ? error : const WorktreeFailure('unreachable');
  final words = l10n.wtFailed(f.code);
  final known = words != l10n.wtFailed('other');
  return known || f.message.trim().isEmpty ? words : l10n.wtFailedSaid(words, f.message.trim());
}

/// Says [text] briefly at the bottom of [context]'s screen.
void sayBriefly(BuildContext context, String text, {Duration duration = const Duration(seconds: 3)}) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: duration));
}

/// How long ago, short (`now`, `24m`, `15h`, `3d`).
String shortAge(BuildContext context, Duration d) {
  final l10n = context.l10n;
  if (d.inMinutes < 1) return l10n.age('now', 0);
  if (d.inHours < 1) return l10n.age('m', d.inMinutes);
  if (d.inDays < 1) return l10n.age('h', d.inHours);
  return l10n.age('d', d.inDays);
}

/// A changed file's icon: a plus added, a pencil modified, a minus deleted, arrows renamed.
IconData fileChangeIcon(FileChangeKind change) => switch (change) {
  FileChangeKind.added => Icons.add_circle_outline_rounded,
  FileChangeKind.modified => Icons.edit_outlined,
  FileChangeKind.deleted => Icons.remove_circle_outline_rounded,
  FileChangeKind.renamed => Icons.drive_file_rename_outline_rounded,
  FileChangeKind.copied => Icons.file_copy_outlined,
  FileChangeKind.typeChanged || FileChangeKind.unknown => Icons.insert_drive_file_outlined,
};

/// A changed file's colour: green added, red deleted, amber otherwise.
Color fileChangeColor(SbColors c, FileChangeKind change) => switch (change) {
  FileChangeKind.added => c.success,
  FileChangeKind.deleted => c.danger,
  _ => c.warning,
};

/// `+12 −3` in green and red, mono.
class LineCounts extends StatelessWidget {
  const LineCounts({super.key, required this.added, required this.deleted, this.fontSize = 12});

  final int added;
  final int deleted;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '+$added',
            style: TextStyle(color: c.success),
          ),
          const TextSpan(text: ' '),
          TextSpan(
            text: '−$deleted',
            style: TextStyle(color: c.danger),
          ),
        ],
      ),
      style: SbTheme.mono(fontSize: fontSize, height: 16 / 12, fontWeight: FontWeight.w600),
    );
  }
}
