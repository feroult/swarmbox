import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/application/link_actions.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../common/presentation/link_sheet.dart';
import '../../common/presentation/screen_frame.dart';
import '../application/file_viewer.dart';
import '../application/folder_browser.dart';
import '../domain/csv_table.dart';
import '../domain/file_doc.dart';
import 'code_view.dart';
import 'file_states.dart';
import 'image_viewer.dart';
import 'json_view.dart';
import 'markdown_view.dart';
import 'other_file_view.dart';
import 'table_view.dart';
import 'web_render_view.dart';

/// A file of the box, pushed over where its path was tapped: the file's name as the title and its folder under it (a
/// tap on them gives the whole path, to copy), the platform's Share (the file itself, through the system's sheet), and
/// the renderer's own toggle (source or formatted, wrap). Pull down to read it again. A picture takes the whole screen
/// instead ([ImageViewer]).
class FileViewerScreen extends ConsumerStatefulWidget {
  const FileViewerScreen({super.key, required this.path, this.cwd, this.siblings});

  /// As tapped (`~/…`, `/tmp/…`, a `:12` or `#L12-L30` kept), relative to [cwd] when relative.
  final String path;
  final String? cwd;

  /// A picture's others to swipe between when they are not its folder's: the pictures of the page it was tapped in.
  final List<String>? siblings;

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

  /// Opens or closes the whole JSON tree from the app bar.
  final _folds = JsonFoldController();

  /// The table last read, and the text it was read from: parsed once for the view and the row count.
  (String?, CsvTable)? _table;

  CsvTable _tableOf(FileDoc doc) {
    final kept = _table;
    if (kept != null && identical(kept.$1, doc.text)) return kept.$2;
    final t = CsvTable.parse(doc.text ?? '', separator: doc.separator);
    _table = (doc.text, t);
    return t;
  }

  @override
  void dispose() {
    _folds.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    unawaited(HapticFeedback.lightImpact());
    try {
      ref.invalidate(fileDocProvider(_request));
      await ref.read(fileDocProvider(_request).future);
    } on Object {
      // The error is shown in place of the file.
    }
  }

  /// The path asked for, made whole with [FileViewerScreen.cwd] when it is relative.
  String get _wanted {
    final p = widget.path;
    final cwd = widget.cwd;
    if (p.startsWith('/') || p.startsWith('~') || cwd == null) return p;
    return cwd.endsWith('/') ? '$cwd$p' : '$cwd/$p';
  }

  /// A missing file's folder: the nearest one of its path that the box still lists, pushed in the browser.
  Future<void> _openFolder() async {
    final folder = await ref.read(folderFinderProvider).nearest(_wanted);
    if (!mounted) return;
    if (folder == null) {
      sayBriefly(context, context.l10n.viewerProblem(FileProblem.unreachable.name));
      return;
    }
    unawaited(context.push(Routes.filesBrowseAt(folder)));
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
      return ImageViewer(
        doc: loaded,
        siblings: widget.siblings,
        requested: widget.path,
        onShare: (d, anchor) => unawaited(_share(d, anchor)),
      );
    }

    // A picture still loading: the black stage already, so the screen does not flash the theme first.
    if (loaded == null && !doc.hasError && looksLikeImage(widget.path)) {
      return const ImageStage();
    }

    final name = loaded?.name ?? _nameOf(widget.path);
    var dir = loaded?.dir ?? _dirOf(widget.path);
    // A table says how many rows it has before its folder.
    if (loaded != null && loaded.kind == FileViewKind.table && !_source) {
      final t = _tableOf(loaded);
      final rows = t.cut
          ? context.l10n.viewerTableRowsCut(CsvTable.maxRows)
          : context.l10n.viewerTableRows(t.rows.length);
      dir = dir.isEmpty ? rows : '$rows · $dir';
    }
    final Widget body;
    if (doc.hasError) {
      final e = doc.error;
      body = FileProblemView(
        problem: e is FileFailure ? e.problem : FileProblem.other,
        onRetry: () => unawaited(_refresh()),
        onOpenFolder: () => unawaited(_openFolder()),
        onAsk: () =>
            unawaited(tellSysopAbout(context, _wanted, draft: context.l10n.viewerMissingAskDraft(_bare(_wanted)))),
      );
    } else if (loaded == null) {
      body = LoadingSlot(
        label: context.l10n.viewerLoading,
        onRetry: () => unawaited(_refresh()),
        child: const FileSkeleton(),
      );
    } else {
      body = _renderer(loaded);
    }

    return Scaffold(
      key: const Key('file-viewer'),
      backgroundColor: c.background,
      body: AdaptiveSafeArea(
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
      FileViewKind.markdown || FileViewKind.json || FileViewKind.table || FileViewKind.html => true,
      _ => false,
    };
    return [
      if (doc.kind == FileViewKind.json && !_source)
        ListenableBuilder(
          listenable: _folds,
          builder: (context, _) => _folds.canFold
              ? button(
                  const Key('viewer-expand-all'),
                  _folds.allOpen ? l10n.viewerJsonCollapseAll : l10n.viewerJsonExpandAll,
                  _folds.allOpen ? Icons.unfold_less_rounded : Icons.unfold_more_rounded,
                  _folds.toggleAll,
                )
              : const SizedBox.shrink(),
        ),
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
          _source
              ? (doc.kind == FileViewKind.html ? l10n.viewerHtmlShowPage : l10n.viewerShowFormatted)
              : l10n.viewerShowSource,
          _source ? _formattedIcon(doc.kind) : Icons.code_rounded,
          () => setState(() => _source = !_source),
        ),
    ];
  }

  static IconData _formattedIcon(FileViewKind kind) => switch (kind) {
    FileViewKind.json => Icons.account_tree_outlined,
    FileViewKind.table => Icons.table_chart_outlined,
    FileViewKind.html => Icons.language_rounded,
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
      FileViewKind.json when !_source => JsonView(doc: doc, fallback: source, controller: _folds),
      FileViewKind.table when !_source => TableView(table: _tableOf(doc)),
      FileViewKind.html when !_source => HtmlFileView(doc: doc),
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

/// The whole path in the platform's action sheet (a `CupertinoActionSheet` on iOS, a Material sheet on Android), with
/// Copy path.
Future<void> _showPath(BuildContext context, String path) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final copy = await showActionSheet<bool>(
    context,
    title: l10n.viewerFullPath,
    message: path,
    actions: [SbAction(label: l10n.viewerCopyPath, value: true, key: const Key('viewer-copy-path'))],
  );
  if (copy != true) return;
  unawaited(HapticFeedback.lightImpact());
  await container.read(linkActionsProvider).copy(path);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(l10n.viewerCopied), duration: const Duration(seconds: 2)));
}
