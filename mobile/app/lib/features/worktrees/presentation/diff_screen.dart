import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../common/presentation/screen_frame.dart';
import '../application/worktree_provider.dart';
import '../domain/unified_diff.dart';
import '../domain/worktree_view.dart';
import 'worktree_words.dart';

/// One changed file's unified diff, pushed from the worktree's files: added lines on green, removed on red, the line
/// numbers before and after in a gutter. Long lines wrap (the phone's default) or scroll sideways (the head's toggle).
/// Swipe left or right for the next or previous file, or use the arrows at the bottom.
class WorktreeDiffScreen extends ConsumerStatefulWidget {
  const WorktreeDiffScreen({super.key, required this.worktreeId, required this.file});

  final String worktreeId;

  /// The file opened first, relative to the worktree's root.
  final String file;

  @override
  ConsumerState<WorktreeDiffScreen> createState() => _WorktreeDiffScreenState();
}

class _WorktreeDiffScreenState extends ConsumerState<WorktreeDiffScreen> {
  PageController? _pages;
  int _index = 0;
  bool? _wrap;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  void _go(int to) {
    unawaited(HapticFeedback.selectionClick());
    unawaited(_pages?.animateToPage(to, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic));
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    _wrap ??= MediaQuery.sizeOf(context).shortestSide < 600;
    final detail = ref.watch(worktreeDetailProvider(widget.worktreeId)).value;
    // Without the detail yet (a deep link), the one file asked for.
    final files =
        detail?.files ?? [ChangedFileRow(path: widget.file, change: FileChangeKind.modified, added: 0, deleted: 0)];
    if (_pages == null && detail != null) {
      _index = files.indexWhere((f) => f.path == widget.file).clamp(0, files.length - 1);
      _pages = PageController(initialPage: _index);
    }
    final current = files[_index.clamp(0, files.length - 1)];
    final pages = _pages;

    return AdaptiveScaffold(
      key: const Key('wt-diff-screen'),
      safeBottom: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHead(
            title: current.name,
            titleKey: const Key('wt-diff-title'),
            after: [
              if (current.dir.isNotEmpty) TextSpan(text: '${current.dir} · '),
              TextSpan(
                text: '+${current.added}',
                style: TextStyle(color: c.success),
              ),
              TextSpan(
                text: ' −${current.deleted}',
                style: TextStyle(color: c.danger),
              ),
            ],
            trailing: Semantics(
              toggled: _wrap,
              child: IconButton(
                key: const Key('wt-diff-wrap'),
                tooltip: l10n.viewerWrapLines,
                constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                onPressed: () {
                  unawaited(HapticFeedback.selectionClick());
                  setState(() => _wrap = !_wrap!);
                },
                icon: Icon(Icons.wrap_text_rounded, size: 22, color: _wrap! ? c.accent : c.textMuted),
              ),
            ),
          ),
          Expanded(
            child: pages == null
                ? _FileDiffPage(worktreeId: widget.worktreeId, file: widget.file, wrap: _wrap!)
                : PageView.builder(
                    key: const Key('wt-diff-pages'),
                    controller: pages,
                    itemCount: files.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) =>
                        _FileDiffPage(worktreeId: widget.worktreeId, file: files[i].path, wrap: _wrap!),
                  ),
          ),
          if (files.length > 1 && pages != null)
            Container(
              decoration: BoxDecoration(
                color: c.background,
                border: Border(top: BorderSide(color: c.separator)),
              ),
              padding: EdgeInsets.fromLTRB(8, 4, 8, 4 + MediaQuery.paddingOf(context).bottom),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('wt-diff-prev'),
                    tooltip: files[(_index - 1).clamp(0, files.length - 1)].name,
                    constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                    onPressed: _index > 0 ? () => _go(_index - 1) : null,
                    icon: const Icon(Icons.chevron_left_rounded, size: 28),
                  ),
                  Expanded(
                    child: Text(
                      l10n.wtDiffOf(_index + 1, files.length),
                      key: const Key('wt-diff-of'),
                      textAlign: TextAlign.center,
                      style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: c.textMuted),
                    ),
                  ),
                  IconButton(
                    key: const Key('wt-diff-next'),
                    tooltip: files[(_index + 1).clamp(0, files.length - 1)].name,
                    constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                    onPressed: _index < files.length - 1 ? () => _go(_index + 1) : null,
                    icon: const Icon(Icons.chevron_right_rounded, size: 28),
                  ),
                ],
              ),
            )
          else
            SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ],
      ),
    );
  }
}

class _FileDiffPage extends ConsumerWidget {
  const _FileDiffPage({required this.worktreeId, required this.file, required this.wrap});

  final String worktreeId;
  final String file;
  final bool wrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final diff = ref.watch(worktreeFileDiffProvider((worktreeId, file)));
    Widget message(IconData icon, String text, {VoidCallback? retry}) => Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: c.textDim),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
            ),
            if (retry != null)
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: retry,
                child: Text(l10n.wtRetry),
              ),
          ],
        ),
      ),
    );
    return switch (diff) {
      AsyncValue(:final value?) when value.binary => message(Icons.image_outlined, l10n.wtDiffBinary),
      AsyncValue(:final value?) when value.isEmpty => message(
        Icons.drive_file_rename_outline_rounded,
        l10n.wtDiffEmpty,
      ),
      AsyncValue(:final value?) => DiffView(key: ValueKey('diff-$file-$wrap'), diff: value, wrap: wrap),
      AsyncValue(:final error?) => message(
        Icons.cloud_off_rounded,
        '${l10n.wtDiffFailed}\n${worktreeFailureWords(context, error)}',
        retry: () => ref.invalidate(worktreeFileDiffProvider((worktreeId, file))),
      ),
      _ => const Center(child: CircularProgressIndicator.adaptive()),
    };
  }
}

/// A file's diff, line by line: a gutter of the line numbers before and after, the line's sign, and its text on the
/// theme's green or red; a hunk's head as a band. Only the lines on screen are built.
class DiffView extends StatelessWidget {
  const DiffView({super.key, required this.diff, required this.wrap});

  final FileDiff diff;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final style = SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.text);
    final scale = MediaQuery.textScalerOf(context);
    final charWidth = (TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scale,
    )..layout()).width;
    final digits = '${diff.widestNumber}'.length.clamp(2, 6);
    final numWidth = charWidth * digits + 8;
    var longest = 0;
    for (final l in diff.lines) {
      if (l.text.length > longest) longest = l.text.length;
    }

    Widget row(int i) {
      if (i == diff.lines.length) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: diff.truncated
              ? Text(
                  context.l10n.wtDiffTruncated,
                  key: const Key('wt-diff-truncated'),
                  textAlign: TextAlign.center,
                  style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
                )
              : const SizedBox.shrink(),
        );
      }
      final l = diff.lines[i];
      if (l.kind == DiffLineKind.hunk) {
        return Container(
          color: c.accentBg,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          margin: EdgeInsets.only(top: i == 0 ? 0 : 6),
          child: Text(
            l.text,
            style: style.copyWith(color: c.accent),
            softWrap: wrap,
          ),
        );
      }
      final (bg, sign, fg) = switch (l.kind) {
        DiffLineKind.added => (c.success.withValues(alpha: 0.14), '+', c.text),
        DiffLineKind.removed => (c.danger.withValues(alpha: 0.14), '−', c.text),
        DiffLineKind.note => (null, ' ', c.textDim),
        _ => (null, ' ', c.textMuted),
      };
      final signColor = switch (l.kind) {
        DiffLineKind.added => c.success,
        DiffLineKind.removed => c.danger,
        _ => c.textDim,
      };
      final numStyle = style.copyWith(color: c.textDim);
      return Container(
        color: bg,
        padding: EdgeInsets.only(right: wrap ? 12 : 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectionContainer.disabled(
              child: Row(
                children: [
                  SizedBox(
                    width: numWidth,
                    child: Text(l.oldNo?.toString() ?? '', textAlign: TextAlign.right, style: numStyle),
                  ),
                  SizedBox(
                    width: numWidth,
                    child: Text(l.newNo?.toString() ?? '', textAlign: TextAlign.right, style: numStyle),
                  ),
                  SizedBox(
                    width: charWidth + 12,
                    child: Text(
                      sign,
                      textAlign: TextAlign.center,
                      style: style.copyWith(color: signColor, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Text(
                l.text.isEmpty ? ' ' : l.text,
                softWrap: wrap,
                style: style.copyWith(color: fg, fontStyle: l.kind == DiffLineKind.note ? FontStyle.italic : null),
              ),
            ),
          ],
        ),
      );
    }

    Widget list() => ListView.builder(
      key: const Key('wt-diff-lines'),
      padding: const EdgeInsets.only(top: 8),
      itemCount: diff.lines.length + 1,
      itemBuilder: (context, i) => row(i),
    );

    if (wrap) return SelectionArea(child: list());
    return LayoutBuilder(
      builder: (context, box) {
        final width = numWidth * 2 + charWidth * (longest + 1) + 48;
        return SingleChildScrollView(
          key: const Key('wt-diff-sideways'),
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width < box.maxWidth ? box.maxWidth : width,
            child: SelectionArea(child: list()),
          ),
        );
      },
    );
  }
}
