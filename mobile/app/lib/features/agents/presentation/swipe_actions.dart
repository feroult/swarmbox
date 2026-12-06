import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// One action behind a swiped row: a coloured button with an icon and a word.
class SwipeAction {
  const SwipeAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
    this.semanticLabel,
    this.key,
  });

  /// The word on its button.
  final String label;

  /// What a screen reader offers, when the button's word is too short to say it (else [label]).
  final String? semanticLabel;
  final IconData icon;

  /// Its button's fill; the icon and word take the screen's background on it.
  final Color color;
  final VoidCallback onPressed;
  final Key? key;
}

/// Swipe actions on a list row, as in Mail or Gmail: drag [child] sideways to show the [leading] actions (from the
/// start edge) or the [trailing] ones (from the end edge). Let go past half of them and they stay open, to tap; a tap
/// on the row, or anywhere else, closes them. Drag on, past [fullSwipe] of the row's width, and a haptic marks the commit point: letting
/// go there runs the outermost action of that side (the first leading, the last trailing). Screen readers get every
/// action as a custom semantic action of the row.
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    super.key,
    required this.child,
    this.leading = const [],
    this.trailing = const [],
    this.borderRadius = BorderRadius.zero,
    this.actionWidth = 84,
    this.fullSwipe = 0.6,
  });

  final Widget child;
  final List<SwipeAction> leading;
  final List<SwipeAction> trailing;

  /// The row's corners: the actions behind it are clipped to them.
  final BorderRadius borderRadius;
  final double actionWidth;

  /// The fraction of the row's width past which letting go runs the outermost action.
  final double fullSwipe;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions> with SingleTickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => setState(() => _dx = _settleTween.evaluate(_settle)));
  Tween<double> _settleTween = Tween(begin: 0, end: 0);

  /// How far the row has moved, in logical pixels: positive towards the end edge (the leading actions show).
  double _dx = 0;
  double _width = 1;
  bool _armed = false;

  double get _leadingWidth => widget.leading.length * widget.actionWidth;
  double get _trailingWidth => widget.trailing.length * widget.actionWidth;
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

  void _update(DragUpdateDetails d) {
    _settle.stop();
    final delta = (d.primaryDelta ?? 0) * (_rtl ? -1 : 1);
    final max = widget.leading.isEmpty ? 0.0 : _width;
    final min = widget.trailing.isEmpty ? 0.0 : -_width;
    final next = (_dx + delta).clamp(min, max);
    final armed = next.abs() >= _width * widget.fullSwipe;
    if (armed != _armed) unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _dx = next;
      _armed = armed;
    });
  }

  void _end(DragEndDetails d) {
    final v = (d.primaryVelocity ?? 0) * (_rtl ? -1 : 1);
    if (_armed) {
      _armed = false;
      final action = _dx > 0 ? widget.leading.first : widget.trailing.last;
      _close();
      action.onPressed();
      return;
    }
    final double target;
    if (_dx > 0) {
      target = (v > 400 || (v > -400 && _dx > _leadingWidth / 2)) ? _leadingWidth : 0;
    } else if (_dx < 0) {
      target = (v < -400 || (v < 400 && -_dx > _trailingWidth / 2)) ? -_trailingWidth : 0;
    } else {
      target = 0;
    }
    _animateTo(target);
  }

  void _run(SwipeAction a) {
    unawaited(HapticFeedback.selectionClick());
    _close();
    a.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = _rtl;
    // Merged into the row's own node, so its actions sit beside the row's (one node, one set of actions).
    return MergeSemantics(
      child: Semantics(
        customSemanticsActions: {
          for (final a in [...widget.leading, ...widget.trailing])
            CustomSemanticsAction(label: a.semanticLabel ?? a.label): a.onPressed,
        },
        child: LayoutBuilder(
          builder: (context, box) {
            _width = box.maxWidth.isFinite ? box.maxWidth : 1;
            final revealed = _dx.abs();
            final showLeading = _dx > 0;
            final actions = showLeading ? widget.leading : widget.trailing;
            // While open, a tap anywhere else closes the actions (as a scroll or a tap elsewhere does in Mail).
            return TapRegion(
              onTapOutside: _open ? (_) => _close() : null,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                excludeFromSemantics: true, // the actions are the row's custom actions, not a scroll
                onHorizontalDragUpdate: _update,
                onHorizontalDragEnd: _end,
                child: ClipRRect(
                  borderRadius: widget.borderRadius,
                  // Only while open: closed, the row draws its own edge, untouched.
                  clipBehavior: _open ? Clip.antiAlias : Clip.none,
                  child: Stack(
                    children: [
                      if (_open)
                        Positioned.fill(
                          child: Align(
                            alignment: (showLeading != rtl) ? Alignment.centerLeft : Alignment.centerRight,
                            child: SizedBox(
                              width: revealed,
                              child: _Buttons(
                                actions: actions,
                                revealed: revealed,
                                armed: _armed,
                                leading: showLeading,
                                onPressed: _run,
                              ),
                            ),
                          ),
                        ),
                      Transform.translate(
                        offset: Offset(rtl ? -_dx : _dx, 0),
                        // While open, a tap on the row closes the actions instead of reaching it.
                        child: _open
                            ? GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _close,
                                child: AbsorbPointer(child: widget.child),
                              )
                            : widget.child,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The revealed buttons, side by side across [revealed] pixels; when [armed], the outermost one takes it all.
class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.actions,
    required this.revealed,
    required this.armed,
    required this.leading,
    required this.onPressed,
  });

  final List<SwipeAction> actions;
  final double revealed;
  final bool armed;
  final bool leading;
  final ValueChanged<SwipeAction> onPressed;

  @override
  Widget build(BuildContext context) {
    final outer = leading ? actions.first : actions.last;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in actions)
          if (!armed || identical(a, outer))
            Expanded(
              child: _Button(action: a, onPressed: () => onPressed(a)),
            ),
      ],
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({required this.action, required this.onPressed});

  final SwipeAction action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Material(
      key: action.key,
      color: action.color,
      child: InkWell(
        onTap: onPressed,
        // The swipe's own semantics carry the actions; the buttons stay out of the tree.
        excludeFromSemantics: true,
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth < 28
              ? const SizedBox.shrink()
              : OverflowBox(
                  maxWidth: math.max(box.maxWidth, 72),
                  child: ExcludeSemantics(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(action.icon, size: 22, color: c.background),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              action.label,
                              maxLines: 1,
                              style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w600, color: c.background),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
