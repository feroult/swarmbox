import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';

/// A sideways scroll whose edges fade where there is more to see (M83): a wide code block or table no longer looks cut
/// at the right edge; its fade says it scrolls, and goes once the end is reached. Nothing fades when it all fits.
///
/// The fade is plain to see (M93): the content is gone at the very edge and comes back over [fade] pixels, so no
/// half-letter reads as cut text. While the end is hidden, a small trailing arrow says "this scrolls" until the person
/// first drags any such scroll sideways (once learned, it stays away for the session). Screen readers hear "Scrolls
/// sideways".
class EdgeFadeScroll extends StatefulWidget {
  const EdgeFadeScroll({super.key, required this.child, this.padding, this.fade = 44});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// How wide each fade is, from gone to fully shown.
  final double fade;

  /// Whether a sideways drag already taught the person that these scroll (the cue then stays away).
  static final learned = ValueNotifier<bool>(false);

  @override
  State<EdgeFadeScroll> createState() => EdgeFadeScrollState();
}

class EdgeFadeScrollState extends State<EdgeFadeScroll> {
  var _start = false;
  var _end = false;

  /// Whether the start or the end fades now (for tests).
  @visibleForTesting
  (bool, bool) get fades => (_start, _end);

  /// Whether the trailing scroll cue shows now (for tests).
  @visibleForTesting
  bool get cue => _end && !EdgeFadeScroll.learned.value;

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

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.horizontal) return false;
    // A drag by the person (not a scroll made by code) teaches it: the cue goes, here and in every other block.
    if (n is ScrollStartNotification && n.dragDetails != null) EdgeFadeScroll.learned.value = true;
    return _onMetrics(n.metrics);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final scroll = NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _onMetrics(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: SingleChildScrollView(
          key: const Key('edge-fade-scroll'),
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          child: widget.child,
        ),
      ),
    );
    // Always the mask (all opaque when nothing fades): the scroll keeps its place in the tree, and its offset.
    final masked = ShaderMask(
      key: const Key('edge-fade'),
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final f = bounds.width <= 0 ? 0.0 : (widget.fade / bounds.width).clamp(0.0, 0.5);
        // A mask, not a colour on screen: only its alpha counts. What shows through is the block's own background.
        // Gone over the edge's first quarter, then an eased return: the last letters vanish instead of thinning.
        const shown = Colors.black;
        const gone = Colors.transparent;
        final half = Colors.black.withValues(alpha: 0.35);
        return LinearGradient(
          colors: [
            _start ? gone : shown,
            _start ? gone : shown,
            _start ? half : shown,
            shown,
            shown,
            _end ? half : shown,
            _end ? gone : shown,
            _end ? gone : shown,
          ],
          stops: [0, f * 0.25, f * 0.65, f, 1 - f, 1 - f * 0.65, 1 - f * 0.25, 1],
        ).createShader(bounds);
      },
      child: scroll,
    );
    return Semantics(
      container: true,
      hint: _start || _end ? context.l10n.edgeFadeScrollsSideways : null,
      child: Stack(
        children: [
          masked,
          // The one-time cue at the trailing edge: drawn over the fade, never in the way of a touch, not read aloud
          // (the hint says it).
          PositionedDirectional(
            end: 4,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ValueListenableBuilder<bool>(
                  valueListenable: EdgeFadeScroll.learned,
                  builder: (context, learned, _) => AnimatedOpacity(
                    key: const Key('edge-fade-cue'),
                    opacity: _end && !learned ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Center(
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: c.surfaceRaised,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.separator),
                        ),
                        child: Icon(Icons.arrow_forward_rounded, size: 15, color: c.textMuted),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
