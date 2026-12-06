import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/application/link_actions.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../application/file_viewer.dart';
import '../domain/file_doc.dart';
import 'code_view.dart';
import 'file_states.dart';
import 'image_viewer.dart';
import 'json_view.dart';
import 'markdown_view.dart';
import 'other_file_view.dart';
import 'table_view.dart';

/// A file of the box, pushed over where its path was tapped: the file's name as the title and its folder under it (a
/// tap on them gives the whole path, to copy), the platform's Share (the file itself, through the system's sheet), and
/// the renderer's own toggle (source or formatted, wrap). Pull down to read it again. A picture takes the whole screen
/// instead ([ImageViewer]).
class FileViewerScreen extends ConsumerStatefulWidget {
  const FileViewerScreen({super.key, required this.path, this.cwd});

  /// As tapped (`~/…`, `/tmp/…`, a `:12` or `#L12-L30` kept), relative to [cwd] when relative.
  final String path;
  final String? cwd;

  @override
  ConsumerState<FileViewerScreen> createState() => _FileViewerScreenState();
}

class _FileViewerScreenState extends ConsumerState<FileViewerScreen> {
  /// Markdown, JSON or a table shown as its plain text.
  bool _source = false;

  /// Code wraps its long lines: on by default on a phone, off on a tablet (set at the first build).
  bool? _wrap;

  /// How much text to read: the box's default, or [fileReadMore] after Load more.
  int? _max;

  FileRequest get _request => (path: widget.path, cwd: widget.cwd, max: _max);

  Future<void> _refresh() async {
    unawaited(HapticFeedback.lightImpact());
    try {
      ref.invalidate(fileDocProvider(_request));
      await ref.read(fileDocProvider(_request).future);
    } on Object {
      // The error is shown in place of the file.
    }
  }

  Future<void> _share(FileDoc doc, BuildContext anchor) async {
    final box = anchor.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final failed = context.l10n.viewerShareFailed;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(fileSharerProvider).share(doc.path, doc.name, origin: origin);
    } on Object {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failed), duration: const Duration(seconds: 2)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    _wrap ??= MediaQuery.sizeOf(context).shortestSide < 600;
    final doc = ref.watch(fileDocProvider(_request));
    final loaded = doc.value;

    // A picture: the whole screen, on black, as Photos shows one.
    if (loaded != null && loaded.kind == FileViewKind.image && !doc.isLoading) {
      return ImageViewer(doc: loaded, onShare: (d, anchor) => unawaited(_share(d, anchor)));
    }

    // A picture still loading: the black stage already, so the screen does not flash the theme first.
    if (loaded == null && !doc.hasError && looksLikeImage(widget.path)) {
      return const ImageStage();
    }

    final name = loaded?.name ?? _nameOf(widget.path);
    final dir = loaded?.dir ?? _dirOf(widget.path);
    final Widget body;
    if (doc.hasError) {
      final e = doc.error;
      body = FileProblemView(
        problem: e is FileFailure ? e.problem : FileProblem.other,
        onRetry: () => unawaited(_refresh()),
      );
    } else if (loaded == null) {
      body = const FileSkeleton();
    } else {
      body = _renderer(loaded);
    }

    return Scaffold(
      key: const Key('file-viewer'),
      backgroundColor: c.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ViewerHead(
              name: name,
              dir: dir,
              path: loaded?.path ?? widget.path,
              actions: [
                if (loaded != null) ..._toggles(loaded),
                if (loaded != null)
                  Builder(
                    builder: (anchor) => IconButton(
                      key: const Key('viewer-share'),
                      tooltip: context.l10n.viewerShare,
                      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                      onPressed: () => unawaited(_share(loaded, anchor)),
                      icon: Icon(shareIcon(context), size: 22, color: c.textMuted),
                    ),
                  ),
              ],
            ),
            Expanded(
              child: RefreshIndicator.adaptive(
                key: const Key('viewer-refresh'),
                color: c.accent,
                // The code's own horizontal scroll sits between the indicator and the lines: any vertical scroll counts.
                notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
                onRefresh: _refresh,
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _toggles(FileDoc doc) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    Widget button(Key key, String tip, IconData icon, VoidCallback onTap, {bool? on}) => Semantics(
      toggled: on,
      child: IconButton(
        key: key,
        tooltip: tip,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        onPressed: () {
          unawaited(HapticFeedback.selectionClick());
          onTap();
        },
        icon: Icon(icon, size: 22, color: on ?? false ? c.accent : c.textMuted),
      ),
    );
    final hasSource = switch (doc.kind) {
      FileViewKind.markdown || FileViewKind.json || FileViewKind.table => true,
      _ => false,
    };
    return [
      if (doc.kind == FileViewKind.code || (hasSource && _source))
        button(
          const Key('viewer-wrap'),
          l10n.viewerWrapLines,
          Icons.wrap_text_rounded,
          () => setState(() => _wrap = !_wrap!),
          on: _wrap,
        ),
      if (hasSource)
        button(
          const Key('viewer-source'),
          _source ? l10n.viewerShowFormatted : l10n.viewerShowSource,
          _source ? _formattedIcon(doc.kind) : Icons.code_rounded,
          () => setState(() => _source = !_source),
        ),
    ];
  }

  static IconData _formattedIcon(FileViewKind kind) => switch (kind) {
    FileViewKind.json => Icons.account_tree_outlined,
    FileViewKind.table => Icons.table_chart_outlined,
    _ => Icons.article_outlined,
  };

  Widget _renderer(FileDoc doc) {
    final more = doc.truncated && (_max ?? 0) < fileReadMore ? () => setState(() => _max = fileReadMore) : null;
    final source = CodeView(
      key: ValueKey('code-${doc.path}-$_wrap'),
      doc: doc,
      language: doc.kind == FileViewKind.markdown ? 'markdown' : doc.language,
      wrap: _wrap!,
      onLoadMore: more,
    );
    return switch (doc.kind) {
      FileViewKind.markdown when !_source => MarkdownView(doc: doc, onLoadMore: more),
      FileViewKind.json when !_source => JsonView(doc: doc, fallback: source),
      FileViewKind.table when !_source => TableView(doc: doc),
      FileViewKind.other => OtherFileView(doc: doc, onOpenIn: (anchor) => unawaited(_share(doc, anchor))),
      _ => source,
    };
  }
}

String _bare(String path) => path.replaceFirst(RegExp(r'(#L\d+(-L?\d+)?|:\d+(:\d+)?)$', caseSensitive: false), '');

String _nameOf(String path) {
  final p = _bare(path);
  final cut = p.lastIndexOf('/');
  return cut < 0 ? p : p.substring(cut + 1);
}

String _dirOf(String path) {
  final p = _bare(path);
  final cut = p.lastIndexOf('/');
  return cut <= 0 ? (cut == 0 ? '/' : '') : p.substring(0, cut);
}

/// The viewer's app bar: Back, the name over its folder (a tap gives the full path), and the actions on the right.
class _ViewerHead extends StatelessWidget {
  const _ViewerHead({required this.name, required this.dir, required this.path, required this.actions});

  final String name;
  final String dir;
  final String path;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Row(
          children: [
            const BackToSysop(),
            Expanded(
              child: Semantics(
                container: true,
                button: true,
                header: true,
                child: InkWell(
                  key: const Key('viewer-title'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => unawaited(_showPath(context, path)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.mono(
                            fontSize: 15,
                            height: 20 / 15,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                        if (dir.isNotEmpty)
                          Text(
                            dir,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// The whole path in a sheet, with Copy.
Future<void> _showPath(BuildContext context, String path) {
  final l10n = context.l10n;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) {
      final c = SbColors.of(sheet);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            key: const Key('viewer-path-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.viewerFullPath,
                textAlign: TextAlign.center,
                style: SbTheme.sans(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: c.textMuted),
              ),
              const SizedBox(height: 8),
              SelectableText(
                path,
                textAlign: TextAlign.center,
                style: SbTheme.mono(fontSize: 13, height: 20 / 13, color: c.text),
              ),
              const SizedBox(height: 16),
              Material(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('viewer-copy-path'),
                  onTap: () async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    Navigator.of(sheet).pop();
                    unawaited(HapticFeedback.lightImpact());
                    await ProviderScope.containerOf(context, listen: false).read(linkActionsProvider).copy(path);
                    messenger
                      ?..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(l10n.viewerCopied), duration: const Duration(seconds: 2)));
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Icon(Icons.copy_rounded, size: 20, color: c.accent),
                          const SizedBox(width: 12),
                          Text(
                            l10n.viewerCopyPath,
                            style: SbTheme.sans(
                              fontSize: 15,
                              height: 22 / 15,
                              fontWeight: FontWeight.w500,
                              color: c.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
