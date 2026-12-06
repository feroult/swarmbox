import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/csv_table.dart';
import '../domain/file_doc.dart';

/// Separated values as a table: the header stays on top, the columns scroll sideways, the first
/// [CsvTable.maxRows] rows. A tap on a row opens it as a sheet of its fields, one under the other: easier than a wide
/// row on a phone.
class TableView extends StatefulWidget {
  const TableView({super.key, required this.doc});

  final FileDoc doc;

  @override
  State<TableView> createState() => _TableViewState();
}

class _TableViewState extends State<TableView> {
  late CsvTable _table;

  @override
  void initState() {
    super.initState();
    _table = CsvTable.parse(widget.doc.text ?? '', separator: widget.doc.separator);
  }

  @override
  void didUpdateWidget(TableView old) {
    super.didUpdateWidget(old);
    if (old.doc.text != widget.doc.text) {
      _table = CsvTable.parse(widget.doc.text ?? '', separator: widget.doc.separator);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final t = _table;
    final cell = SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.text);
    final head = SbTheme.sans(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: c.textMuted);
    final scale = MediaQuery.textScalerOf(context);
    double measure(String s, TextStyle style) => (TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scale,
      maxLines: 1,
    )..layout()).width;
    // Each column as wide as its widest cell among the first rows, between 64 and 240.
    final widths = [
      for (var i = 0; i < t.columns; i++)
        ([
                  measure(t.header[i], head),
                  for (final r in t.rows.take(60)) measure(r[i], cell),
                ].reduce((a, b) => a > b ? a : b) +
                28)
            .clamp(64.0, 240.0),
    ];
    final total = widths.fold<double>(0, (s, w) => s + w) + 16;
    final foot = t.cut ? 1 : 0;

    Widget line(List<String> cells, TextStyle style, {Key? key, VoidCallback? onTap, Color? color}) => Material(
      color: color ?? c.background,
      child: InkWell(
        key: key,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (var i = 0; i < cells.length; i++)
                  SizedBox(
                    width: widths[i],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                      child: Text(cells[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final width = total < box.maxWidth ? box.maxWidth : total;
        return SingleChildScrollView(
          key: const Key('table-sideways'),
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, child: line(t.header, head, color: c.surfaceRaised)),
                Container(height: 1, color: c.separator),
                Expanded(
                  child: ListView.builder(
                    key: const Key('table-rows'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 40),
                    itemCount: t.rows.length + foot,
                    itemBuilder: (context, i) {
                      if (i == t.rows.length) {
                        return Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            context.l10n.viewerRowsCut(CsvTable.maxRows),
                            style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
                          ),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          line(
                            t.rows[i],
                            cell,
                            key: Key('table-row-$i'),
                            color: i.isOdd ? c.surface : c.background,
                            onTap: () {
                              unawaited(HapticFeedback.selectionClick());
                              unawaited(_showRow(context, t, i));
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Row [index] of [t] as a sheet: each field's name over its value, the values selectable.
Future<void> _showRow(BuildContext context, CsvTable t, int index) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheet) {
    final c = SbColors.of(sheet);
    final row = t.rows[index];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
      child: SafeArea(
        child: Column(
          key: const Key('table-row-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                sheet.l10n.viewerRowTitle(index + 1),
                style: SbTheme.sans(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, color: c.text),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Container(
                    decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < t.columns; i++) ...[
                          if (i > 0)
                            Padding(
                              padding: const EdgeInsets.only(left: 14),
                              child: Container(height: 1, color: c.separator),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.header[i],
                                  style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                                ),
                                const SizedBox(height: 2),
                                SelectableText(
                                  row[i].isEmpty ? '—' : row[i],
                                  style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.text),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  },
);
