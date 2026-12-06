import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../domain/csv_table.dart';

/// How tight the table is: a pinch in makes it tighter, a pinch out roomier.
enum TableDensity {
  compact(cell: 12.5, head: 12, row: 32, pad: 6),
  regular(cell: 14, head: 13, row: 48, pad: 8),
  roomy(cell: 16, head: 14, row: 56, pad: 10);

  const TableDensity({required this.cell, required this.head, required this.row, required this.pad});

  final double cell;
  final double head;
  final double row;
  final double pad;
}

/// Separated values as a table: the header stays on top and the first column at the left while the others scroll
/// sideways under them; a fade and "3 more columns" at the right edge while columns are hidden past it (a tap on it
/// scrolls there). A tap on a row opens it as a sheet of its fields, one under the other: easier than a wide row on a
/// phone. A pinch makes it tighter or roomier.
class TableView extends StatefulWidget {
  const TableView({super.key, required this.table});

  final CsvTable table;

  @override
  State<TableView> createState() => _TableViewState();
}

class _TableViewState extends State<TableView> {
  final _sideways = ScrollController();
  TableDensity _density = TableDensity.regular;

  /// The two fingers of a pinch, and how far apart they were when the density last changed.
  final _fingers = <int, Offset>{};
  double? _pinchFrom;

  @override
  void dispose() {
    _sideways.dispose();
    super.dispose();
  }

  double get _spread {
    final p = _fingers.values.toList();
    return (p[0] - p[1]).distance;
  }

  void _down(PointerDownEvent e) {
    _fingers[e.pointer] = e.localPosition;
    _pinchFrom = _fingers.length == 2 ? _spread : null;
  }

  void _move(PointerMoveEvent e) {
    if (!_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.localPosition;
    final from = _pinchFrom;
    if (_fingers.length != 2 || from == null || from < 1) return;
    final ratio = _spread / from;
    final values = TableDensity.values;
    final next = ratio > 1.3
        ? values[(_density.index + 1).clamp(0, values.length - 1)]
        : ratio < 0.77
        ? values[(_density.index - 1).clamp(0, values.length - 1)]
        : _density;
    if (next != _density) {
      unawaited(HapticFeedback.selectionClick());
      setState(() => _density = next);
    }
    if (ratio > 1.3 || ratio < 0.77) _pinchFrom = _spread;
  }

  void _up(PointerEvent e) {
    _fingers.remove(e.pointer);
    _pinchFrom = null;
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final t = widget.table;
    final d = _density;
    final cell = SbTheme.sans(fontSize: d.cell, height: 1.4, color: c.text);
    final head = SbTheme.sans(fontSize: d.head, height: 1.4, fontWeight: FontWeight.w600, color: c.textMuted);
    final scale = MediaQuery.textScalerOf(context);
    double measure(String s, TextStyle style) => (TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scale,
      maxLines: 1,
    )..layout()).width;
    final textHeight = (TextPainter(
      text: TextSpan(text: 'Ag', style: cell),
      textDirection: TextDirection.ltr,
      textScaler: scale,
      maxLines: 1,
    )..layout()).height;
    final rowHeight = d.row > textHeight + 8 ? d.row : textHeight + 8;
    // Each column as wide as its widest cell among the first rows, between 56 and 240.
    final natural = [
      for (var i = 0; i < t.columns; i++)
        ([
                  measure(t.header[i], head),
                  for (final r in t.rows.take(60)) measure(r[i], cell),
                ].reduce((a, b) => a > b ? a : b) +
                d.pad * 2 +
                12)
            .clamp(56.0, 240.0),
    ];
    const edge = 8.0;

    return LayoutBuilder(
      builder: (context, box) {
        // The first column stays in view: never more than two fifths of the screen.
        final widths = [
          for (var i = 0; i < natural.length; i++) i == 0 ? natural[0].clamp(0.0, box.maxWidth * 0.4) : natural[i],
        ];
        final total = widths.fold<double>(0, (s, w) => s + w) + edge * 2;
        final width = total < box.maxWidth ? box.maxWidth : total;
        final first = widths.isEmpty ? 0.0 : widths.first;

        Widget text(String s, TextStyle style) => Padding(
          padding: EdgeInsets.symmetric(horizontal: d.pad),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          ),
        );

        Widget line(List<String> cells, TextStyle style, Color color, {Key? key, VoidCallback? onTap}) => Material(
          color: color,
          child: InkWell(
            key: key,
            onTap: onTap,
            child: SizedBox(
              height: rowHeight,
              child: Stack(
                children: [
                  Row(
                    children: [
                      SizedBox(width: edge + first),
                      for (var i = 1; i < cells.length; i++) SizedBox(width: widths[i], child: text(cells[i], style)),
                    ],
                  ),
                  // The first column, held at the left edge of the screen while the rest scroll under it.
                  if (cells.isNotEmpty)
                    AnimatedBuilder(
                      animation: _sideways,
                      builder: (context, child) {
                        final x = _sideways.hasClients ? _sideways.offset.clamp(0.0, width) : 0.0;
                        return Transform.translate(
                          offset: Offset(x, 0),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: color,
                              border: x > 0 ? Border(right: BorderSide(color: c.separator)) : null,
                            ),
                            child: child,
                          ),
                        );
                      },
                      child: SizedBox(
                        width: edge + first,
                        height: rowHeight,
                        child: Padding(
                          padding: const EdgeInsets.only(left: edge),
                          child: text(cells[0], style),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );

        final table = SingleChildScrollView(
          key: const Key('table-sideways'),
          controller: _sideways,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, child: line(t.header, head, c.surfaceRaised)),
                Container(height: 1, color: c.separator),
                Expanded(
                  child: ListView.builder(
                    key: const Key('table-rows'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 40),
                    itemCount: t.rows.length + (t.cut ? 1 : 0),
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
                      return line(
                        t.rows[i],
                        cell,
                        i.isOdd ? c.surface : c.background,
                        key: Key('table-row-$i'),
                        onTap: () {
                          unawaited(HapticFeedback.selectionClick());
                          unawaited(_showRow(context, t, i));
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );

        return Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            fit: StackFit.expand,
            children: [
              table,
              // The columns hidden past the right edge: a fade over the rows, and how many in the header.
              AnimatedBuilder(
                animation: _sideways,
                builder: (context, _) {
                  final offset = _sideways.hasClients ? _sideways.offset : 0.0;
                  final right = offset + box.maxWidth;
                  var x = edge;
                  var hidden = 0;
                  for (final w in widths) {
                    if (x + w > right + 1) hidden++;
                    x += w;
                  }
                  if (hidden == 0) return const Positioned(top: 0, right: 0, child: SizedBox.shrink());
                  return Positioned(
                    top: 0,
                    right: 0,
                    bottom: 0,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.bottomRight,
                      children: [
                        IgnorePointer(
                          child: Container(
                            width: 32,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [c.background.withValues(alpha: 0), c.background.withValues(alpha: 0.9)],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 12,
                          bottom: 16 + MediaQuery.paddingOf(context).bottom,
                          child: _MoreColumns(
                            key: const Key('table-more-columns'),
                            count: hidden,
                            onTap: () {
                              unawaited(HapticFeedback.selectionClick());
                              final to = (offset + box.maxWidth * 0.8).clamp(0.0, _sideways.position.maxScrollExtent);
                              unawaited(
                                _sideways.animateTo(
                                  to,
                                  duration: const Duration(milliseconds: 280),
                                  curve: Curves.easeOut,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "3 more columns →": a chip floating at the bottom right while columns are hidden past the edge; a tap scrolls to
/// them.
class _MoreColumns extends StatelessWidget {
  const _MoreColumns({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      button: true,
      child: Material(
        color: c.surfaceRaised,
        elevation: 2,
        shadowColor: c.background,
        shape: StadiumBorder(side: BorderSide(color: c.separator)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.l10n.viewerTableMoreColumns(count),
                    style: SbTheme.sans(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: c.accent),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_forward_rounded, size: 16, color: c.accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Row [index] of [t] as a sheet: each field's name over its value, the values selectable.
Future<void> _showRow(BuildContext context, CsvTable t, int index) => showSbSheet<void>(
  context,
  builder: (sheet, scroll) {
    final c = SbColors.of(sheet);
    final row = t.rows[index];
    return SingleChildScrollView(
      key: const Key('table-row-sheet'),
      controller: scroll,
      child: Column(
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Container(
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
          ),
        ],
      ),
    );
  },
);
