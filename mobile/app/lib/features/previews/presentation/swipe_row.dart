import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// One action behind a list row, uncovered by swiping the row sideways.
class SwipeAction {
  const SwipeAction({
    required this.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.semanticLabel,
    this.color,
  });

  final Key key;
  final String label;

  /// What a screen reader offers when the button's word is too short (defaults to [label]).
  final String? semanticLabel;
  final IconData icon;

  /// Given the action's own context (Share anchors the system's sheet on it).
  final void Function(BuildContext context) onTap;

  /// Its background; the accent when null.
  final Color? color;
}

/// A list row with leading and trailing swipe actions, as iOS Mail and Android lists have them: drag the row sideways
/// to uncover the [leading] (from the start edge) or [trailing] (from the end edge) actions; let go past half of them
/// (or flick) and they stay open. Dragging past [fullSwipe] of the row's width arms the outermost action of that side
/// (when [fullSwipeLeading] / [fullSwipeTrailing] is true) with a haptic at the commit point; letting go runs it.
/// Screen readers get every action as a custom semantic action of the row.
class SwipeRow extends StatefulWidget {
  const SwipeRow({
    super.key,
    this.leading = const [],
    this.trailing = const [],
    required this.child,
    this.background,
    this.fullSwipe = 0.65,
    this.fullSwipeLeading = true,
    this.fullSwipeTrailing = false,
  });

  final List<SwipeAction> leading;
  final List<SwipeAction> trailing;
  final Widget child;

  /// The row's own colour, which hides the actions while it is closed.
  final Color? background;

  /// Fraction of the row's width past which letting go commits the outermost action.
  final double fullSwipe;

  /// Whether dragging past [fullSwipe] towards the end edge commits [leading.first].
  final bool fullSwipeLeading;

  /// Whether dragging past [fullSwipe] towards the start edge commits [trailing.last].
  final bool fullSwipeTrailing;

  /// The width of one revealed action button.
  static const actionWidth = 76.0;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> with SingleTickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => setState(() => _dx = _settleTween.evaluate(_settle)));
  Tween<double> _settleTween = Tween(begin: 0, end: 0);

  /// Horizontal offset in logical pixels: positive reveals [leading], negative reveals [trailing].
  double _dx = 0;
  double _width = 1;
  bool _armed = false;

  double get _leadingWidth => widget.leading.length * SwipeRow.actionWidth;
  double get _trailingWidth => widget.trailing.length * SwipeRow.actionWidth;
  bool get _open => _dx != 0;

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  void _animateTo(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _settle.stop();
      setState(() => _dx = target);
      return;
    }
    _settleTween = Tween(begin: _dx, end: target);
    _settle.reset();
    unawaited(_settle.forward());
  }

  void _close() => _animateTo(0);

  bool _canFullSwipe(double dx) =>
      (dx > 0 && widget.fullSwipeLeading && widget.leading.isNotEmpty) ||
      (dx < 0 && widget.fullSwipeTrailing && widget.trailing.isNotEmpty);

  void _drag(DragUpdateDetails d) {
    _settle.stop();
    final delta = (d.primaryDelta ?? 0) * (_rtl ? -1 : 1);
    final max = widget.leading.isEmpty ? 0.0 : (widget.fullSwipeLeading ? _width : _leadingWidth);
    final min = widget.trailing.isEmpty ? 0.0 : -(widget.fullSwipeTrailing ? _width : _trailingWidth);
    final next = (_dx + delta).clamp(min, max);
    final armed = _canFullSwipe(next) && next.abs() >= _width * widget.fullSwipe;
    if (armed != _armed) unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _dx = next;
      _armed = armed;
    });
  }

  void _settleDrag(DragEndDetails d) {
    final v = (d.primaryVelocity ?? 0) * (_rtl ? -1 : 1);
    if (_armed) {
      _armed = false;
      final action = _dx > 0 ? widget.leading.first : widget.trailing.last;
      _close();
      action.onTap(context);
      return;
    }
    final double target;
    if (_dx > 0) {
      final open = v > 300 || (v >= -300 && _dx > _leadingWidth / 2);
      if (open && _dx < _leadingWidth) unawaited(HapticFeedback.selectionClick());
      target = open ? _leadingWidth : 0;
    } else if (_dx < 0) {
      final open = v < -300 || (v <= 300 && -_dx > _trailingWidth / 2);
      if (open && -_dx < _trailingWidth) unawaited(HapticFeedback.selectionClick());
      target = open ? -_trailingWidth : 0;
    } else {
      target = 0;
    }
    _animateTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    if (widget.leading.isEmpty && widget.trailing.isEmpty) return widget.child;
    final rtl = _rtl;
    return Semantics(
      customSemanticsActions: {
        for (final a in [...widget.leading, ...widget.trailing])
          CustomSemanticsAction(label: a.semanticLabel ?? a.label): () => a.onTap(context),
      },
      child: LayoutBuilder(
        builder: (context, box) {
          _width = box.maxWidth.isFinite ? box.maxWidth : 1;
          final revealed = _dx.abs();
          final showLeading = _dx > 0;
          final actions = showLeading ? widget.leading : widget.trailing;
          final outer = actions.isEmpty ? null : (showLeading ? actions.first : actions.last);
          return TapRegion(
            onTapOutside: _open ? (_) => _close() : null,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onHorizontalDragUpdate: _drag,
              onHorizontalDragEnd: _settleDrag,
              child: Stack(
                children: [
                  if (_open && actions.isNotEmpty)
                    Positioned.fill(
                      child: Align(
                        alignment: (showLeading != rtl) ? Alignment.centerLeft : Alignment.centerRight,
                        child: SizedBox(
                          width: revealed,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final a in actions)
                                if (!_armed || identical(a, outer))
                                  Expanded(
                                    child: _ActionButton(
                                      action: a,
                                      onTap: (ctx) {
                                        _close();
                                        a.onTap(ctx);
                                      },
                                      color: a.color ?? c.accent,
                                      foreground: c.background,
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(rtl ? -_dx : _dx, 0),
                    child: Material(
                      color: widget.background ?? c.surfaceRaised,
                      child: _open
                          ? GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _close,
                              child: AbsorbPointer(child: widget.child),
                            )
                          : widget.child,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.action, required this.onTap, required this.color, required this.foreground});

  final SwipeAction action;
  final void Function(BuildContext) onTap;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    child: InkWell(
      key: action.key,
      onTap: () => onTap(context),
      excludeFromSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(action.icon, size: 20, color: foreground),
            const SizedBox(height: 4),
            Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.sans(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: foreground),
            ),
          ],
        ),
      ),
    ),
  );
}
