import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../application/highlight.dart';
import '../domain/code_lines.dart';
import '../domain/file_doc.dart';

/// The type of code: mono 12.5 on lines of 19.
TextStyle codeStyle(SbColors c) => SbTheme.mono(fontSize: 12.5, height: 19 / 12.5, color: c.text);

/// The colour of a highlight scope (`keyword`, `title.function`, `string`…), from the theme's roles.
TextStyle? scopeStyle(SbColors c, String? scope) {
  if (scope == null) return null;
  final head = scope.split('.').first;
  return switch (head) {
    'keyword' || 'built_in' || 'literal' || 'selector-tag' || 'doctag' => TextStyle(color: c.accent),
    'string' || 'regexp' || 'addition' || 'char' => TextStyle(color: c.success),
    'number' || 'symbol' || 'bullet' || 'link' => TextStyle(color: c.attention),
    'comment' || 'quote' => TextStyle(color: c.textDim, fontStyle: FontStyle.italic),
    'title' || 'section' || 'function' || 'attr' || 'attribute' || 'name' => TextStyle(color: c.accentBright),
    'type' || 'class' || 'tag' || 'selector-class' || 'selector-id' => TextStyle(color: c.warning),
    'meta' || 'params' || 'variable' || 'template-variable' || 'property' => TextStyle(color: c.textMuted),
    'deletion' => TextStyle(color: c.danger),
    'emphasis' => const TextStyle(fontStyle: FontStyle.italic),
    'strong' => const TextStyle(fontWeight: FontWeight.w700),
    _ => null,
  };
}

/// [line]'s runs as spans in their scopes' colours.
TextSpan codeLineSpan(SbColors c, CodeLine line) => TextSpan(
  children: [for (final r in line) TextSpan(text: r.text, style: scopeStyle(c, r.scope))],
);

/// Code and plain text: highlighted, line numbers in a gutter, the system's text selection. Long lines wrap when
/// [wrap] (the phone's default), else the text scrolls sideways. The lines the path pointed at (`#L10-L20`) are
/// tinted and opened at; only the lines on screen are built.
class CodeView extends StatefulWidget {
  const CodeView({super.key, required this.doc, required this.wrap, this.language, this.onLoadMore});

  final FileDoc doc;
  final bool wrap;
  final String? language;

  /// Reads more of a truncated file; null when there is no more to read.
  final VoidCallback? onLoadMore;

  @override
  State<CodeView> createState() => _CodeViewState();
}

class _CodeViewState extends State<CodeView> {
  static const _center = Key('code-center');
  late List<CodeLine> _lines;
  late int _longest;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(CodeView old) {
    super.didUpdateWidget(old);
    if (old.doc.text != widget.doc.text || old.language != widget.language) _read();
  }

  void _read() {
    _lines = highlightLines(widget.doc.text ?? '', widget.language);
    _longest = 0;
    for (final l in _lines) {
      final n = l.fold<int>(0, (s, r) => s + r.text.length);
      if (n > _longest) _longest = n;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final style = codeStyle(c);
    final scale = MediaQuery.textScalerOf(context);
    final digits = '${_lines.length}'.length;
    final charWidth = (TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scale,
    )..layout()).width;
    final gutter = charWidth * (digits < 2 ? 2 : digits) + 20;
    final from = widget.doc.line;
    final to = widget.doc.endLine ?? from;
    // The line the path pointed at opens a little below the top, the lines before it above (scrolled to).
    final first = from == null ? 0 : (from - 1).clamp(0, _lines.isEmpty ? 0 : _lines.length - 1);

    Widget row(int i) {
      final tinted = from != null && i + 1 >= from && i + 1 <= to!;
      return Container(
        key: tinted && i + 1 == from ? const Key('code-target') : null,
        color: tinted ? c.accentBg : null,
        padding: EdgeInsets.only(right: widget.wrap ? 16 : 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: gutter,
              child: SelectionContainer.disabled(
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    '${i + 1}',
                    textAlign: TextAlign.right,
                    style: style.copyWith(color: tinted ? c.accent : c.textDim),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text.rich(codeLineSpan(c, _lines[i]), style: style, softWrap: widget.wrap),
            ),
          ],
        ),
      );
    }

    final footer = widget.doc.truncated
        ? _TruncatedFoot(doc: widget.doc, onLoadMore: widget.onLoadMore)
        : const SizedBox(height: 32);
    Widget list(double? width) {
      final scroll = CustomScrollView(
        key: const Key('code-lines'),
        center: _center,
        anchor: first == 0 ? 0 : 0.15,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverList(delegate: SliverChildBuilderDelegate((context, i) => row(first - 1 - i), childCount: first)),
          SliverPadding(
            key: _center,
            padding: EdgeInsets.only(top: first == 0 ? 8 : 0),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, i) => row(first + i), childCount: _lines.length - first),
            ),
          ),
          SliverToBoxAdapter(child: footer),
        ],
      );
      return width == null ? scroll : SizedBox(width: width, child: scroll);
    }

    if (widget.wrap) return SelectionArea(child: list(null));
    return LayoutBuilder(
      builder: (context, box) {
        final width = gutter + charWidth * _longest + 40;
        return SingleChildScrollView(
          key: const Key('code-sideways'),
          scrollDirection: Axis.horizontal,
          child: SelectionArea(child: list(width < box.maxWidth ? box.maxWidth : width)),
        );
      },
    );
  }
}

/// Under a file the box sent only the start of: how much of it, and Load more when there is more to read.
class _TruncatedFoot extends StatelessWidget {
  const _TruncatedFoot({required this.doc, required this.onLoadMore});

  final FileDoc doc;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final shown = (doc.text ?? '').length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      child: Column(
        key: const Key('viewer-truncated'),
        children: [
          Text(
            l10n.viewerTruncated(formatSize(shown), formatSize(doc.size)),
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
          ),
          if (onLoadMore != null) ...[
            const SizedBox(height: 8),
            TextButton(
              key: const Key('viewer-load-more'),
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: onLoadMore,
              child: Text(l10n.viewerLoadMore),
            ),
          ],
        ],
      ),
    );
  }
}
