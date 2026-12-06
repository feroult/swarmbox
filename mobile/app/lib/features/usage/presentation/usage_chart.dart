import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// One series of bars, a bar per bucket, drawn with a `CustomPaint` (no chart package): thin bars rounded at the top
/// and anchored to the baseline, a 2 px gap between them, one recessive line at the top value with its label at its
/// end, and three ticks. The [partial] bar (today, still counting) is drawn lighter and hatched, never as a gap.
///
/// Touch and drag scrubs: a finger on the chart picks the bar under it, [onScrub] reports it (a selection tick of the
/// haptics at each new bar) and null when the finger lifts; the picked bar stays bright, the others dim. No tooltips:
/// the screen shows the touched bar in its hero, as the Health and Stocks apps do. A screen reader hears [summary].
class UsageChart extends StatefulWidget {
  const UsageChart({
    super.key,
    required this.values,
    required this.ticks,
    required this.topLabel,
    required this.summary,
    required this.hint,
    this.scale,
    this.partial,
    this.selected,
    this.onScrub,
    this.height = 176,
  });

  final List<double> values;

  /// The labels under the first, middle and last bars (the ones it can fit), by bar index.
  final Map<int, String> ticks;

  /// The value of the line at the top of the plot, in words (`$4`).
  final String topLabel;
  final String summary;
  final String hint;

  /// What a screen reader hears of the top line (`Top line, $50`); [topLabel] without it.
  final String? scale;

  /// The bar still counting (the last, when the box's clock is in it), or null.
  final int? partial;
  final int? selected;
  final ValueChanged<int?>? onScrub;
  final double height;

  /// The top of the plot for [max]: a round number above it (1, 2 or 5 times a power of ten), so the line's label
  /// reads plainly.
  static double niceTop(double max) {
    if (max <= 0) return 1;
    final p = math.pow(10, (math.log(max) / math.ln10).floor()).toDouble();
    for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (m * p >= max) return m * p;
    }
    return 10 * p;
  }

  @override
  State<UsageChart> createState() => _UsageChartState();
}

class _UsageChartState extends State<UsageChart> {
  int? _touched;

  int? _indexAt(double dx, double width) {
    final n = widget.values.length;
    if (n == 0 || width <= 0) return null;
    return (dx / width * n).floor().clamp(0, n - 1);
  }

  void _touch(Offset local, double width) {
    final i = _indexAt(local.dx, width);
    if (i == null || i == _touched) return;
    _touched = i;
    HapticFeedback.selectionClick();
    widget.onScrub?.call(i);
  }

  void _lift() {
    if (_touched == null) return;
    _touched = null;
    widget.onScrub?.call(null);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      container: true,
      label: widget.summary,
      value: widget.scale ?? widget.topLabel,
      hint: widget.hint,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          return GestureDetector(
            key: const Key('usage-chart'),
            behavior: HitTestBehavior.opaque,
            // A horizontal drag: a finger down shows its bar at once; if the list's vertical scroll wins the gesture,
            // the cancel lifts it.
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragDown: (d) => _touch(d.localPosition, width),
            onHorizontalDragUpdate: (d) => _touch(d.localPosition, width),
            onHorizontalDragEnd: (_) => _lift(),
            onHorizontalDragCancel: _lift,
            child: SizedBox(
              height: widget.height,
              width: width,
              child: CustomPaint(
                painter: _BarsPainter(
                  values: widget.values,
                  ticks: widget.ticks,
                  topLabel: widget.topLabel,
                  selected: widget.selected,
                  partial: widget.partial,
                  bar: c.accent,
                  dim: c.accent.withValues(alpha: 0.32),
                  line: c.separator,
                  baseline: c.separatorStrong,
                  label: c.textDim,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.ticks,
    required this.topLabel,
    required this.selected,
    required this.partial,
    required this.bar,
    required this.dim,
    required this.line,
    required this.baseline,
    required this.label,
  });

  final List<double> values;
  final Map<int, String> ticks;
  final String topLabel;
  final int? selected;
  final int? partial;
  final Color bar, dim, line, baseline, label;

  static const _tickBand = 22.0;
  static const _topBand = 8.0;

  /// The least height of the partial bar, so a day that has just begun still shows as one.
  static const _partialStub = 6.0;

  TextPainter _text(String s) => TextPainter(
    text: TextSpan(
      text: s,
      style: SbTheme.mono(fontSize: 10.5, height: 14 / 10.5, color: label),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final plotTop = _topBand;
    final plotBottom = size.height - _tickBand;
    final plotHeight = plotBottom - plotTop;
    final max = values.fold(0.0, math.max);
    final top = UsageChart.niceTop(max);

    // The recessive line at the top value, its label at its right end, on it; the baseline under the bars.
    final linePaint = Paint()
      ..color = line
      ..strokeWidth = 1;
    final scaleText = _text(topLabel);
    final lineEnd = math.max(0.0, size.width - scaleText.width - 6);
    canvas.drawLine(Offset(0, plotTop + 0.5), Offset(lineEnd, plotTop + 0.5), linePaint);
    scaleText.paint(canvas, Offset(size.width - scaleText.width, plotTop + 0.5 - scaleText.height / 2));

    final n = values.length;
    if (n > 0) {
      final slot = size.width / n;
      final gap = slot >= 6 ? 2.0 : 0.0;
      final w = math.max(1.0, slot - gap);
      for (var i = 0; i < n; i++) {
        final v = values[i];
        final current = partial == i;
        // An empty bucket has no bar; touched, it shows a stub, so the finger sees where it is. The partial bar always
        // shows: a day that has only begun is not a missing one.
        if (v <= 0 && selected != i && !current) continue;
        final h = math.max(current ? _partialStub : 2.0, v / top * plotHeight);
        final r = math.min(4.0, w / 2);
        final left = i * slot + gap / 2;
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(left, plotBottom - h, w, h),
          topLeft: Radius.circular(r),
          topRight: Radius.circular(r),
        );
        final color = selected == null || selected == i ? bar : dim;
        if (!current) {
          canvas.drawRRect(rect, Paint()..color = color);
          continue;
        }
        // So far: a lighter fill under diagonal hatching of the bar's own colour.
        canvas
          ..save()
          ..clipRRect(rect)
          ..drawRRect(rect, Paint()..color = color.withValues(alpha: color.a * 0.3));
        final hatch = Paint()
          ..color = color
          ..strokeWidth = 1.5;
        for (var x = left - h; x < left + w; x += 5) {
          canvas.drawLine(Offset(x, plotBottom), Offset(x + h, plotBottom - h), hatch);
        }
        canvas.restore();
      }
      // The ticks, centred under their bars and kept inside the chart.
      for (final MapEntry(key: i, value: s) in ticks.entries) {
        if (i < 0 || i >= n) continue;
        final t = _text(s);
        final x = (i * slot + slot / 2 - t.width / 2).clamp(0.0, math.max(0.0, size.width - t.width)).toDouble();
        t.paint(canvas, Offset(x, plotBottom + 6));
      }
    }
    canvas.drawLine(
      Offset(0, plotBottom + 0.5),
      Offset(size.width, plotBottom + 0.5),
      Paint()
        ..color = baseline
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      !listEquals(old.values, values) ||
      old.selected != selected ||
      old.partial != partial ||
      old.topLabel != topLabel ||
      old.bar != bar ||
      old.label != label ||
      !mapEquals(old.ticks, ticks);
}
