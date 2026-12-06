import 'package:material_ui/material_ui.dart';

/// A sideways scroll whose edges fade where there is more to see (M83): a wide code block or table no longer looks cut
/// at the right edge; its fade says it scrolls, and goes once the end is reached. Nothing fades when it all fits.
class EdgeFadeScroll extends StatefulWidget {
  const EdgeFadeScroll({super.key, required this.child, this.padding, this.fade = 28});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// How wide each fade is.
  final double fade;

  @override
  State<EdgeFadeScroll> createState() => EdgeFadeScrollState();
}

class EdgeFadeScrollState extends State<EdgeFadeScroll> {
  var _start = false;
  var _end = false;

  /// Whether the start or the end fades now (for tests).
  @visibleForTesting
  (bool, bool) get fades => (_start, _end);

  bool _onMetrics(ScrollMetrics m) {
    final start = m.pixels > m.minScrollExtent + 0.5;
    final end = m.pixels < m.maxScrollExtent - 0.5;
    if (start != _start || end != _end) {
      setState(() {
        _start = start;
        _end = end;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scroll = NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _onMetrics(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => n.metrics.axis == Axis.horizontal && _onMetrics(n.metrics),
        child: SingleChildScrollView(
          key: const Key('edge-fade-scroll'),
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          child: widget.child,
        ),
      ),
    );
    // Always the mask (all opaque when nothing fades): the scroll keeps its place in the tree, and its offset.
    return ShaderMask(
      key: const Key('edge-fade'),
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final f = bounds.width <= 0 ? 0.0 : (widget.fade / bounds.width).clamp(0.0, 0.5);
        // A mask, not a colour on screen: only its alpha counts.
        const shown = Colors.black;
        const gone = Colors.transparent;
        return LinearGradient(
          colors: [_start ? gone : shown, shown, shown, _end ? gone : shown],
          stops: [0, f, 1 - f, 1],
        ).createShader(bounds);
      },
      child: scroll,
    );
  }
}
