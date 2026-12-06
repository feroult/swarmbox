import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/application/link_actions.dart';
import '../domain/file_doc.dart';
import '../domain/json_tree.dart';
import 'file_states.dart';

/// JSON as a tree that folds: a tap on an object or an array opens or closes it, a long press on a row copies its
/// value. Rows are 48 high at least. A file that is not JSON shows [fallback] (its source) under a word saying so.
class JsonView extends ConsumerStatefulWidget {
  const JsonView({super.key, required this.doc, required this.fallback});

  final FileDoc doc;
  final Widget fallback;

  @override
  ConsumerState<JsonView> createState() => _JsonViewState();
}

class _JsonViewState extends ConsumerState<JsonView> {
  JsonTree? _tree;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(JsonView old) {
    super.didUpdateWidget(old);
    if (old.doc.text != widget.doc.text) _parse();
  }

  void _parse() {
    try {
      _tree = widget.doc.truncated ? null : JsonTree.parse(widget.doc.text ?? '');
    } on FormatException {
      _tree = null;
    }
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
      padding: const EdgeInsets.only(top: 4, bottom: 40),
      itemCount: rows.length,
      itemBuilder: (context, i) => _JsonRowTile(
        row: rows[i],
        onToggle: () {
          unawaited(HapticFeedback.selectionClick());
          setState(() => tree.toggle(rows[i].id));
        },
        onCopy: (text) async {
          unawaited(HapticFeedback.lightImpact());
          final copied = context.l10n.viewerCopied;
          await ref.read(linkActionsProvider).copy(text);
          if (context.mounted) sayBriefly(context, copied);
        },
      ),
    );
  }
}

class _JsonRowTile extends StatelessWidget {
  const _JsonRowTile({required this.row, required this.onToggle, required this.onCopy});

  final JsonRow row;
  final VoidCallback onToggle;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final mono = SbTheme.mono(fontSize: 13, height: 20 / 13, color: c.text);
    final key = row.key;
    final valueColor = switch (row.type) {
      JsonType.string => c.success,
      JsonType.number => c.attention,
      JsonType.boolean || JsonType.nul => c.accent,
      _ => c.textDim,
    };
    final summary = switch (row.type) {
      JsonType.object => '{ ${l10n.viewerJsonKeys(row.count)} }',
      JsonType.array => '[ ${l10n.viewerJsonItems(row.count)} ]',
      _ => row.value ?? '',
    };
    return Semantics(
      button: row.isContainer,
      expanded: row.isContainer ? row.open : null,
      child: InkWell(
        key: Key('json-row-${row.id}'),
        onTap: row.isContainer && row.count > 0 ? onToggle : null,
        onLongPress: () => onCopy(row.isContainer ? (key ?? '') : (row.value ?? '')),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: EdgeInsets.fromLTRB(8.0 + row.depth * 16, 12, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: row.isContainer && row.count > 0
                      ? AnimatedRotation(
                          turns: row.open ? 0.25 : 0,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 120),
                          child: Icon(Icons.chevron_right_rounded, size: 20, color: c.textDim),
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
                        TextSpan(
                          text: row.isContainer && row.open ? (row.type == JsonType.object ? '{' : '[') : summary,
                          style: TextStyle(color: valueColor),
                        ),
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
