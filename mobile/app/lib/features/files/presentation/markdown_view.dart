import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../agent_detail/domain/terminal_links.dart';
import '../../agent_detail/presentation/terminal_link_hits.dart';
import '../../common/application/link_actions.dart';
import '../../common/presentation/link_sheet.dart';
import '../application/file_viewer.dart';
import '../application/highlight.dart';
import '../domain/doc_links.dart';
import '../domain/file_doc.dart';
import 'code_view.dart';
import 'file_states.dart';

/// The widest a page of prose gets: a readable measure on a tablet.
const proseMeasure = 680.0;

/// The Markdown the viewer reads: GitHub's (tables, task lists, strikethrough, autolinks) and its alerts.
final _extensions = md.ExtensionSet([
  ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
  const md.AlertBlockSyntax(),
], md.ExtensionSet.gitHubFlavored.inlineSyntaxes);

/// [text] as Markdown's tree of nodes.
List<md.Node> parseMarkdown(String text) =>
    md.Document(extensionSet: _extensions, encodeHtml: false).parseLines(text.replaceAll('\r\n', '\n').split('\n'));

/// A Markdown file drawn as native widgets: headings, paragraphs, lists and task lists, tables that scroll sideways
/// on their own, GitHub's alerts in the theme's colours, code blocks with Copy, pictures of the box that open full
/// screen. A link: a tap opens it (a web address in the browser view, a file of the box in another viewer), a long
/// press gives its action sheet. The system's text selection; the text follows the system's size.
class MarkdownView extends ConsumerStatefulWidget {
  const MarkdownView({super.key, required this.doc, this.onLoadMore});

  final FileDoc doc;
  final VoidCallback? onLoadMore;

  @override
  ConsumerState<MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends ConsumerState<MarkdownView> {
  late List<md.Node> _nodes;

  /// The page's pictures of the box, in order: what the viewer swipes between once one is tapped.
  late List<String> _pictures;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(MarkdownView old) {
    super.didUpdateWidget(old);
    if (old.doc.text != widget.doc.text || old.doc.dir != widget.doc.dir) _parse();
  }

  void _parse() {
    _nodes = parseMarkdown(widget.doc.text ?? '');
    _pictures = markdownPictures(_nodes, dir: widget.doc.dir);
  }

  @override
  Widget build(BuildContext context) {
    final blocks = _nodes.where((n) => n is! md.Text || n.text.trim().isNotEmpty).toList();
    final foot = widget.doc.truncated ? 1 : 0;
    return MdPictures(
      paths: _pictures,
      child: SelectionArea(
        child: ListView.builder(
          key: const Key('markdown'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          itemCount: blocks.length + foot,
          itemBuilder: (context, i) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: proseMeasure),
              child: SizedBox(
                width: double.infinity,
                child: i < blocks.length
                    ? MdBlock(node: blocks[i], dir: widget.doc.dir, first: i == 0)
                    : _MdTruncated(doc: widget.doc, onLoadMore: widget.onLoadMore),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pictures of the box in [nodes] (Markdown's tree), resolved from [dir], in the page's order, each once.
List<String> markdownPictures(List<md.Node> nodes, {required String dir}) {
  final found = <String>{};
  void walk(md.Node n) {
    if (n is! md.Element) return;
    if (n.tag == 'img') {
      final link = resolveDocLink(n.attributes['src'] ?? '', dir: dir);
      if (link.kind == DocLinkKind.file && looksLikeImage(link.target)) found.add(link.target);
    }
    n.children?.forEach(walk);
  }

  nodes.forEach(walk);
  return found.toList();
}

/// The page's pictures of the box ([markdownPictures]), for an [MdImage] to open the viewer with them as siblings.
class MdPictures extends InheritedWidget {
  const MdPictures({super.key, required this.paths, required super.child});

  final List<String> paths;

  static List<String> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MdPictures>()?.paths ?? const [];

  @override
  bool updateShouldNotify(MdPictures old) => !listEquals(old.paths, paths);
}

class _MdTruncated extends StatelessWidget {
  const _MdTruncated({required this.doc, required this.onLoadMore});

  final FileDoc doc;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        key: const Key('viewer-truncated'),
        children: [
          Divider(color: c.separator),
          Text(
            l10n.viewerTruncated(formatSize((doc.text ?? '').length), formatSize(doc.size)),
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
          ),
          if (onLoadMore != null)
            TextButton(
              key: const Key('viewer-load-more'),
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: onLoadMore,
              child: Text(l10n.viewerLoadMore),
            ),
        ],
      ),
    );
  }
}

/// The type of prose: sans 15 on 24.
TextStyle _prose(SbColors c) => SbTheme.sans(fontSize: 15, height: 24 / 15, color: c.text);

/// One block of Markdown (a heading, a paragraph, a list, a table, a code block…), in the folder [dir] its relative
/// links and pictures are read against.
class MdBlock extends StatelessWidget {
  const MdBlock({super.key, required this.node, required this.dir, this.first = false});

  final md.Node node;
  final String dir;

  /// The first block of the page: no space above.
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final n = node;
    if (n is md.Text) return _MdParagraph(nodes: [n], dir: dir, style: _prose(c));
    if (n is! md.Element) return const SizedBox.shrink();
    final top = first ? 0.0 : 12.0;
    switch (n.tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final level = int.parse(n.tag.substring(1));
        final size = const [24.0, 20.0, 17.0, 15.0, 14.0, 13.0][level - 1];
        final heading = Semantics(
          header: true,
          child: _MdParagraph(
            nodes: n.children ?? const [],
            dir: dir,
            style: SbTheme.sans(
              fontSize: size,
              height: (size + 8) / size,
              fontWeight: FontWeight.w700,
              color: level == 6 ? c.textMuted : c.text,
            ),
          ),
        );
        return Padding(
          padding: EdgeInsets.only(top: first ? 4 : (level <= 2 ? 24 : 18), bottom: 4),
          child: level <= 2
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading,
                    const SizedBox(height: 6),
                    Container(height: 1, color: c.separator),
                  ],
                )
              : heading,
        );
      case 'p':
        final kids = n.children ?? const [];
        // A picture on its own line: the whole width.
        if (kids.length == 1 && kids.first is md.Element && (kids.first as md.Element).tag == 'img') {
          final img = kids.first as md.Element;
          return Padding(
            padding: EdgeInsets.only(top: top),
            child: MdImage(src: img.attributes['src'] ?? '', alt: img.attributes['alt'] ?? '', dir: dir),
          );
        }
        return Padding(
          padding: EdgeInsets.only(top: top),
          child: _MdParagraph(nodes: kids, dir: dir, style: _prose(c)),
        );
      case 'ul' || 'ol':
        return Padding(
          padding: EdgeInsets.only(top: top),
          child: _MdList(list: n, dir: dir),
        );
      case 'blockquote':
        return Padding(
          padding: EdgeInsets.only(top: top),
          child: _MdQuote(color: c.separatorStrong, children: _blocks(n.children, dir)),
        );
      case 'div' when (n.attributes['class'] ?? '').contains('markdown-alert'):
        return Padding(
          padding: EdgeInsets.only(top: top + 4),
          child: _MdAlert(alert: n, dir: dir),
        );
      case 'pre':
        final code = n.children?.whereType<md.Element>().where((e) => e.tag == 'code').firstOrNull;
        final lang = (code?.attributes['class'] ?? '').replaceFirst('language-', '');
        return Padding(
          padding: EdgeInsets.only(top: top + 4),
          child: MdCodeBlock(code: (code ?? n).textContent, language: lang.isEmpty ? null : lang),
        );
      case 'table':
        return Padding(
          padding: EdgeInsets.only(top: top + 4),
          child: _MdTable(table: n, dir: dir),
        );
      case 'hr':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Container(height: 1, color: c.separatorStrong),
        );
      case 'section' || 'div':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _blocks(n.children, dir));
      default:
        return Padding(
          padding: EdgeInsets.only(top: top),
          child: _MdParagraph(nodes: [n], dir: dir, style: _prose(c)),
        );
    }
  }
}

const _blockTags = {
  'p', 'ul', 'ol', 'pre', 'blockquote', 'table', 'hr', 'div', 'section', //
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
};

/// [nodes] as blocks: runs of inline nodes (a tight list item's text) gathered into paragraphs.
List<Widget> _blocks(List<md.Node>? nodes, String dir, {bool firstTight = true}) {
  final out = <Widget>[];
  final inline = <md.Node>[];
  void flush() {
    if (inline.isEmpty) return;
    out.add(_InlineRun(nodes: List.of(inline), dir: dir));
    inline.clear();
  }

  for (final n in nodes ?? const <md.Node>[]) {
    if (n is md.Element && _blockTags.contains(n.tag)) {
      flush();
      out.add(MdBlock(node: n, dir: dir, first: out.isEmpty && firstTight));
    } else {
      inline.add(n);
    }
  }
  flush();
  return out;
}

class _InlineRun extends StatelessWidget {
  const _InlineRun({required this.nodes, required this.dir});

  final List<md.Node> nodes;
  final String dir;

  @override
  Widget build(BuildContext context) => _MdParagraph(nodes: nodes, dir: dir, style: _prose(SbColors.of(context)));
}

/// A quote: a bar on the left, the text muted.
class _MdQuote extends StatelessWidget {
  const _MdQuote({required this.color, required this.children});

  final Color color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(left: BorderSide(color: color, width: 3)),
    ),
    padding: const EdgeInsets.only(left: 14),
    child: DefaultTextStyle.merge(
      style: TextStyle(color: SbColors.of(context).textMuted),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  );
}

/// A GitHub alert (`> [!NOTE]`): its kind's icon and word over the text, on a tint of its colour.
class _MdAlert extends StatelessWidget {
  const _MdAlert({required this.alert, required this.dir});

  final md.Element alert;
  final String dir;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final kind = RegExp(r'markdown-alert-(\w+)').firstMatch(alert.attributes['class'] ?? '')?.group(1) ?? 'note';
    final (color, icon) = switch (kind) {
      'tip' => (c.success, Icons.lightbulb_outline_rounded),
      'important' => (c.accent, Icons.feedback_outlined),
      'warning' => (c.warning, Icons.warning_amber_rounded),
      'caution' => (c.danger, Icons.report_outlined),
      _ => (c.accentBright, Icons.info_outline_rounded),
    };
    final body = (alert.children ?? const <md.Node>[])
        .where((n) => !(n is md.Element && (n.attributes['class'] ?? '') == 'markdown-alert-title'))
        .toList();
    return Container(
      key: Key('md-alert-$kind'),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border(left: BorderSide(color: color, width: 3)),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                context.l10n.viewerAlert(kind),
                style: SbTheme.sans(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: color),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ..._blocks(body, dir),
        ],
      ),
    );
  }
}

/// A list: bullets or numbers, or a task list's boxes, each item's blocks beside its mark.
class _MdList extends StatelessWidget {
  const _MdList({required this.list, required this.dir});

  final md.Element list;
  final String dir;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final ordered = list.tag == 'ol';
    final start = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    final items = (list.children ?? const <md.Node>[]).whereType<md.Element>().where((e) => e.tag == 'li').toList();
    final style = _prose(c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, li) in items.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
            child: () {
              final (box, kids) = _checkbox(li);
              final Widget mark;
              if (box != null) {
                mark = Semantics(
                  label: box ? l10n.viewerChecked : l10n.viewerUnchecked,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      box ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                      size: 20,
                      color: box ? c.success : c.textDim,
                    ),
                  ),
                );
              } else {
                mark = ExcludeSemantics(
                  child: Text(
                    ordered ? '${start + i}.' : '•',
                    textAlign: TextAlign.right,
                    style: style.copyWith(color: c.textDim, fontWeight: ordered ? FontWeight.w500 : FontWeight.w700),
                  ),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: ordered ? 26 : 20, child: mark),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _blocks(kids, dir)),
                  ),
                ],
              );
            }(),
          ),
      ],
    );
  }

  /// A task item's box (ticked or not) and the item without it; null for a plain item.
  static (bool?, List<md.Node>) _checkbox(md.Element li) {
    bool? box;
    List<md.Node> strip(List<md.Node> nodes) => [
      for (final n in nodes)
        if (n is md.Element && n.tag == 'input' && n.attributes['type'] == 'checkbox')
          ...() {
            box = n.attributes.containsKey('checked');
            return const <md.Node>[];
          }()
        else if (n is md.Element && n.tag == 'p' && box == null)
          md.Element(n.tag, strip(n.children ?? const []))
        else
          n,
    ];
    final kids = strip(li.children ?? const []);
    return (box, kids);
  }
}

/// A Markdown table: header in bold, cells aligned as the source says, scrolling sideways on its own when wide.
class _MdTable extends StatelessWidget {
  const _MdTable({required this.table, required this.dir});

  final md.Element table;
  final String dir;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final rows = <(bool, List<md.Element>)>[];
    for (final part in (table.children ?? const <md.Node>[]).whereType<md.Element>()) {
      for (final tr in (part.children ?? const <md.Node>[]).whereType<md.Element>().where((e) => e.tag == 'tr')) {
        rows.add((part.tag == 'thead', (tr.children ?? const <md.Node>[]).whereType<md.Element>().toList()));
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    final width = rows.fold<int>(0, (w, r) => r.$2.length > w ? r.$2.length : w);
    TextAlign alignOf(md.Element cell) {
      final a =
          cell.attributes['align'] ??
          RegExp(r'text-align:\s*(\w+)').firstMatch(cell.attributes['style'] ?? '')?.group(1);
      return switch (a) {
        'right' => TextAlign.right,
        'center' => TextAlign.center,
        _ => TextAlign.left,
      };
    }

    return SingleChildScrollView(
      key: const Key('md-table'),
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: c.separator),
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder(
            horizontalInside: BorderSide(color: c.separator),
            verticalInside: BorderSide(color: c.separator),
          ),
          children: [
            for (final (head, cells) in rows)
              TableRow(
                decoration: BoxDecoration(color: head ? c.surfaceRaised : null),
                children: [
                  for (var i = 0; i < width; i++)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 56, maxWidth: 280),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: i < cells.length
                            ? _MdParagraph(
                                nodes: cells[i].children ?? const [],
                                dir: dir,
                                textAlign: alignOf(cells[i]),
                                style: SbTheme.sans(
                                  fontSize: 14,
                                  height: 20 / 14,
                                  fontWeight: head ? FontWeight.w600 : FontWeight.w400,
                                  color: c.text,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A fenced code block: highlighted, scrolling sideways, its language and Copy (with a haptic) above it. A Mermaid
/// block shows its source under a "diagram" chip.
class MdCodeBlock extends StatelessWidget {
  const MdCodeBlock({super.key, required this.code, this.language});

  final String code;
  final String? language;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final text = code.endsWith('\n') ? code.substring(0, code.length - 1) : code;
    final mermaid = language == 'mermaid';
    final lines = highlightLines(text, mermaid ? null : language);
    final style = codeStyle(c);
    return Container(
      key: Key(mermaid ? 'md-mermaid' : 'md-code'),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.separator),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                if (mermaid)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(999)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.schema_outlined, size: 14, color: c.accentBright),
                        const SizedBox(width: 4),
                        Text(
                          l10n.viewerDiagram,
                          style: SbTheme.sans(
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w500,
                            color: c.accentBright,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    language ?? '',
                    style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                  ),
                const Spacer(),
                SelectionContainer.disabled(
                  child: IconButton(
                    key: const Key('md-code-copy'),
                    tooltip: l10n.viewerCopyCode,
                    constraints: const BoxConstraints.tightFor(width: 48, height: 44),
                    onPressed: () async {
                      unawaited(HapticFeedback.lightImpact());
                      final copied = l10n.viewerCopied;
                      await ProviderScope.containerOf(context, listen: false).read(linkActionsProvider).copy(text);
                      if (context.mounted) sayBriefly(context, copied);
                    },
                    icon: Icon(Icons.copy_rounded, size: 18, color: c.textMuted),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Text.rich(
              TextSpan(
                children: [
                  for (final (i, l) in lines.indexed) ...[if (i > 0) const TextSpan(text: '\n'), codeLineSpan(c, l)],
                ],
              ),
              style: style,
              softWrap: false,
            ),
          ),
        ],
      ),
    );
  }
}

/// A picture of the page: one of the box (read through `/files/raw`) or of the web; a tap opens it full screen (one
/// of the box, with the page's other pictures to swipe to) or in the browser view. While it loads, a quiet box; when it cannot, its alt text.
class MdImage extends ConsumerWidget {
  const MdImage({super.key, required this.src, required this.alt, required this.dir, this.inline = false});

  final String src;
  final String alt;
  final String dir;
  final bool inline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final link = resolveDocLink(src, dir: dir);
    Widget framed(Widget child) => ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: inline ? 120 : 420),
        child: child,
      ),
    );
    Widget failed() => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, size: 18, color: c.textDim),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              alt.isNotEmpty ? alt : context.l10n.viewerImageFailed,
              style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
            ),
          ),
        ],
      ),
    );
    final Widget picture;
    VoidCallback? onTap;
    switch (link.kind) {
      case DocLinkKind.file:
        final bytes = ref.watch(fileBytesProvider(link.target));
        picture = bytes.when(
          data: (b) => framed(Image.memory(b, fit: BoxFit.contain, errorBuilder: (_, _, _) => failed())),
          error: (_, _) => failed(),
          loading: () => Container(
            height: inline ? 60 : 160,
            decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(8)),
          ),
        );
        // Full screen, swiping to the page's other pictures.
        final pictures = MdPictures.of(context);
        onTap = () => unawaited(
          context.push(Routes.fileView(link.target), extra: pictures.contains(link.target) ? pictures : null),
        );
      case DocLinkKind.web:
        picture = framed(Image.network(link.target, fit: BoxFit.contain, errorBuilder: (_, _, _) => failed()));
        onTap = () => unawaited(ref.read(linkActionsProvider).openInApp(link.target));
      case DocLinkKind.anchor || DocLinkKind.other:
        picture = failed();
    }
    return Semantics(
      image: true,
      button: onTap != null,
      label: alt,
      child: GestureDetector(
        key: Key('md-image-$src'),
        onTap: onTap,
        child: Align(alignment: Alignment.centerLeft, child: picture),
      ),
    );
  }
}

/// Inline Markdown as one text: emphasis, strong, code, strikethrough, links (a tap opens one, a long press gives its
/// sheet; a long press elsewhere is the text selection's), pictures inline.
class _MdParagraph extends ConsumerStatefulWidget {
  const _MdParagraph({required this.nodes, required this.dir, required this.style, this.textAlign});

  final List<md.Node> nodes;
  final String dir;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  ConsumerState<_MdParagraph> createState() => _MdParagraphState();
}

class _MdParagraphState extends ConsumerState<_MdParagraph> {
  final _recognizers = <TapGestureRecognizer>[];
  final _text = GlobalKey();
  List<LinkRange> _ranges = const [];

  @override
  void dispose() {
    _dropRecognizers();
    super.dispose();
  }

  void _dropRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  /// A link of the page as the terminal's links are ([TerminalLink]): what M05's sheet and tap rules take.
  TerminalLink? _asLink(DocLink l) => switch (l.kind) {
    DocLinkKind.web => TerminalLink(TerminalLinkKind.url, l.target),
    DocLinkKind.file => TerminalLink(TerminalLinkKind.path, l.target),
    _ => null,
  };

  void _open(DocLink l) {
    switch (l.kind) {
      case DocLinkKind.web:
        final failed = context.l10n.linkOpenFailed;
        unawaited(() async {
          if (!await ref.read(linkActionsProvider).openInApp(l.target) && mounted) sayBriefly(context, failed);
        }());
      case DocLinkKind.file:
        unawaited(context.push(Routes.fileView(l.target)));
      case DocLinkKind.anchor || DocLinkKind.other:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    _dropRecognizers();
    final ranges = <LinkRange>[];
    var offset = 0;

    InlineSpan walk(md.Node n, TextStyle style, DocLink? link, TapGestureRecognizer? tap) {
      if (n is md.Text) {
        final t = n.text.replaceAll('\n', ' '); // a soft line break of the source is a space
        offset += t.length;
        return TextSpan(text: t, style: style, recognizer: tap);
      }
      if (n is! md.Element) return const TextSpan();
      switch (n.tag) {
        case 'br':
          offset += 1;
          return const TextSpan(text: '\n');
        case 'img':
          offset += 1; // a WidgetSpan is one character of the text
          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: MdImage(
              src: n.attributes['src'] ?? '',
              alt: n.attributes['alt'] ?? '',
              dir: widget.dir,
              inline: true,
            ),
          );
        case 'a':
          final href = n.attributes['href'] ?? '';
          final target = resolveDocLink(href, dir: widget.dir);
          final r = TapGestureRecognizer()..onTap = () => _open(target);
          _recognizers.add(r);
          final start = offset;
          final span = TextSpan(
            style: style.merge(linkStyle(c.accent)),
            children: [
              for (final k in n.children ?? const <md.Node>[]) walk(k, style.merge(linkStyle(c.accent)), target, r),
            ],
          );
          final asLink = _asLink(target);
          if (asLink != null) ranges.add((start: start, end: offset, link: asLink));
          return span;
        case 'code':
          final t = n.textContent;
          offset += t.length;
          return TextSpan(
            text: t,
            recognizer: tap,
            style: style.merge(
              SbTheme.mono(
                fontSize: (style.fontSize ?? 15) * 0.88,
                color: link != null ? c.accent : c.accentBright,
              ).copyWith(backgroundColor: c.surfaceRaised),
            ),
          );
        case 'input':
          return const TextSpan();
        default:
          final next = switch (n.tag) {
            'em' || 'i' => style.copyWith(fontStyle: FontStyle.italic),
            'strong' || 'b' => style.copyWith(fontWeight: FontWeight.w700),
            'del' || 's' => style.copyWith(decoration: TextDecoration.lineThrough, color: c.textMuted),
            _ => style,
          };
          return TextSpan(children: [for (final k in n.children ?? const <md.Node>[]) walk(k, next, link, tap)]);
      }
    }

    final span = TextSpan(children: [for (final n in widget.nodes) walk(n, widget.style, null, null)]);
    _ranges = ranges;
    final text = Text.rich(span, key: _text, textAlign: widget.textAlign, style: widget.style);
    if (_ranges.isEmpty) return text;
    return LinkGestures(
      hit: (global) => linkAt(_text.currentContext, global, _ranges),
      onPress: (_) {},
      onLongPress: (hit) => unawaited(longPressLink(context, hit.link, anchor: hit.rect)),
      child: text,
    );
  }
}
