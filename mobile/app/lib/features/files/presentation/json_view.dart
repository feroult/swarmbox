import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/application/link_actions.dart';
import '../domain/file_doc.dart';
import '../domain/json_tree.dart';
import 'file_states.dart';

/// How far each level of the tree is indented.
const _indent = 16.0;

/// The width of the fold chevron's column.
const _chevron = 24.0;

/// Lets the app bar open or close the whole tree of the [JsonView] it is given to, and tells it when that changes.
class JsonFoldController extends ChangeNotifier {
  _JsonViewState? _view;

  /// There is a tree to fold (the file read as JSON).
  bool get canFold => _view?._tree != null;

  /// Every container is open.
  bool get allOpen => _view?._tree?.allOpen ?? false;

  /// Opens every container, or back to the first level when they all are.
  void toggleAll() => _view?._toggleAll();

  void _changed() => notifyListeners();
}

/// JSON as a tree that folds, compact as code: a tap on an object or an array opens or closes it (a tap on its
/// closing brace too), a long press on a row offers Copy value and Copy path. Guides mark each level; a folded
/// container says how many keys or items it holds. A file that is not JSON shows [fallback] (its source) under a word
/// saying so.
class JsonView extends ConsumerStatefulWidget {
  const JsonView({super.key, required this.doc, required this.fallback, this.controller});

  final FileDoc doc;
  final Widget fallback;
  final JsonFoldController? controller;

  @override
  ConsumerState<JsonView> createState() => _JsonViewState();
}

class _JsonViewState extends ConsumerState<JsonView> {
  JsonTree? _tree;

  @override
  void initState() {
    super.initState();
    _parse();
    _attach(widget.controller);
  }

  @override
  void didUpdateWidget(JsonView old) {
    super.didUpdateWidget(old);
    if (old.doc.text != widget.doc.text) _parse();
    if (old.controller != widget.controller) {
      if (old.controller?._view == this) old.controller?._view = null;
      _attach(widget.controller);
    }
  }

  @override
  void dispose() {
    final controller = widget.controller;
    if (controller?._view == this) controller?._view = null;
    super.dispose();
  }

  void _attach(JsonFoldController? controller) {
    if (controller == null) return;
    controller._view = this;
    // The app bar learns there is a tree to fold, after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && controller._view == this) controller._changed();
    });
  }

  void _parse() {
    try {
      _tree = widget.doc.truncated ? null : JsonTree.parse(widget.doc.text ?? '');
    } on FormatException {
      _tree = null;
    }
  }

  void _toggleAll() {
    final tree = _tree;
    if (tree == null) return;
    setState(() => tree.allOpen ? tree.collapseAll() : tree.expandAll());
    widget.controller?._changed();
  }

  void _toggle(JsonTree tree, String id) {
    unawaited(HapticFeedback.selectionClick());
    setState(() => tree.toggle(id));
    widget.controller?._changed();
  }

  Future<void> _offerCopy(JsonRow row) async {
    unawaited(HapticFeedback.mediumImpact());
    final l10n = context.l10n;
    final what = await showActionSheet<String>(
      context,
      title: row.path.isEmpty ? null : row.path,
      actions: [
        SbAction(label: l10n.viewerJsonCopyValue, value: row.copyText, key: const Key('json-copy-value')),
        if (row.path.isNotEmpty)
          SbAction(label: l10n.viewerJsonCopyPath, value: row.path, key: const Key('json-copy-path')),
      ],
    );
    if (what == null || !mounted) return;
    unawaited(HapticFeedback.lightImpact());
    final copied = l10n.viewerCopied;
    await ref.read(linkActionsProvider).copy(what);
    if (mounted) sayBriefly(context, copied);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final tree = _tree;
    if (tree == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: c.attentionBg,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              context.l10n.viewerNotJson,
              style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.text),
            ),
          ),
          Expanded(child: widget.fallback),
        ],
      );
    }
    final rows = tree.rows;
    return ListView.builder(
      key: const Key('json-tree'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 40),
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final row = rows[i];
        return _JsonRowTile(
          row: row,
          onToggle: (row.isContainer && row.count > 0) ? () => _toggle(tree, row.id) : null,
          onLongPress: row.closing ? null : () => unawaited(_offerCopy(row)),
        );
      },
    );
  }
}

class _JsonRowTile extends StatelessWidget {
  const _JsonRowTile({required this.row, required this.onToggle, required this.onLongPress});

  final JsonRow row;
  final VoidCallback? onToggle;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final mono = SbTheme.mono(fontSize: 13, height: 20 / 13, color: c.text);
    final key = row.key;
    final brace = row.type == JsonType.object ? '{' : '[';
    final close = row.type == JsonType.object ? '}' : ']';
    final valueColor = switch (row.type) {
      JsonType.string => c.success,
      JsonType.number => c.attention,
      JsonType.boolean || JsonType.nul => c.accent,
      _ => c.textDim,
    };
    final count = switch (row.type) {
      JsonType.object => l10n.viewerJsonKeys(row.count),
      JsonType.array => l10n.viewerJsonItems(row.count),
      _ => '',
    };
    final InlineSpan value;
    if (row.closing) {
      value = TextSpan(
        text: close,
        style: TextStyle(color: c.textDim),
      );
    } else if (row.isContainer && row.open) {
      value = TextSpan(
        text: brace,
        style: TextStyle(color: c.textDim),
      );
    } else if (row.isContainer) {
      // Folded: the braces around how much it holds, the count in the accent so it reads as "there is more here".
      value = TextSpan(
        children: [
          TextSpan(
            text: '$brace ',
            style: TextStyle(color: c.textDim),
          ),
          TextSpan(
            text: count,
            style: TextStyle(color: c.textMuted),
          ),
          TextSpan(
            text: ' $close',
            style: TextStyle(color: c.textDim),
          ),
        ],
      );
    } else {
      value = TextSpan(
        text: row.value ?? '',
        style: TextStyle(color: valueColor),
      );
    }
    final left = 8.0 + row.depth * _indent;
    return Semantics(
      button: onToggle != null,
      expanded: row.isContainer && !row.closing && row.count > 0 ? row.open : null,
      child: InkWell(
        key: Key(row.closing ? 'json-close-${row.id}' : 'json-row-${row.id}'),
        onTap: onToggle,
        onLongPress: onLongPress,
        child: CustomPaint(
          painter: _Guides(depth: row.depth, color: c.separator),
          child: Padding(
            padding: EdgeInsets.fromLTRB(left, 6, 16, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _chevron,
                  height: 20,
                  child: !row.closing && row.isContainer && row.count > 0
                      ? AnimatedRotation(
                          turns: row.open ? 0.25 : 0,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 120),
                          child: Icon(Icons.chevron_right_rounded, size: 18, color: c.textDim),
                        )
                      : null,
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (key != null) ...[
                          TextSpan(
                            text: key,
                            style: TextStyle(color: c.accentBright),
                          ),
                          TextSpan(
                            text: ': ',
                            style: TextStyle(color: c.textDim),
                          ),
                        ],
                        value,
                      ],
                    ),
                    style: mono,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A faint vertical line for each level a row sits in, under its parents' chevrons: the tree's shape at a glance.
class _Guides extends CustomPainter {
  const _Guides({required this.depth, required this.color});

  final int depth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (depth == 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var d = 0; d < depth; d++) {
      final x = (8.0 + d * _indent + _chevron / 2).roundToDouble() + 0.5;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_Guides old) => old.depth != depth || old.color != color;
}
