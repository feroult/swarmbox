import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// One action behind a list row, uncovered by swiping the row towards the start.
class SwipeAction {
  const SwipeAction({required this.key, required this.label, required this.icon, required this.onTap, this.color});

  final Key key;
  final String label;
  final IconData icon;

  /// Given the action's own context (Share anchors the system's sheet on it).
  final void Function(BuildContext context) onTap;

  /// Its background; the accent when null.
  final Color? color;
}

/// A list row with trailing swipe actions, as iOS Mail and Android lists have them: drag the row towards the start and
/// the actions show behind it; let go past half (or flick) and it stays open, a light haptic says so. A tap on the
/// open row closes it. Screen readers get the actions as the row's custom actions.
class SwipeRow extends StatefulWidget {
  const SwipeRow({super.key, required this.actions, required this.child, this.background});

  final List<SwipeAction> actions;
  final Widget child;

  /// The row's own colour, which hides the actions while it is closed.
  final Color? background;

  /// The width of one action.
  static const actionWidth = 80.0;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> with SingleTickerProviderStateMixin {
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));

  double get _width => widget.actions.length * SwipeRow.actionWidth;

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d) {
    final delta = (d.primaryDelta ?? 0) / _width;
    final dir = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    _open.value = (_open.value - delta * dir).clamp(0.0, 1.0);
  }

  void _settle(DragEndDetails d) {
    final v = (d.primaryVelocity ?? 0) * (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
    final open = v < -300 || (v <= 300 && _open.value > 0.5);
    _to(open);
  }

  void _to(bool open) {
    if (open && _open.value < 1) HapticFeedback.selectionClick();
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = open ? 1 : 0;
      return;
    }
    if (open) {
      _open.forward();
    } else {
      _open.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    if (widget.actions.isEmpty) return widget.child;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Semantics(
      customSemanticsActions: {
        for (final a in widget.actions) CustomSemanticsAction(label: a.label): () => a.onTap(context),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: _drag,
        onHorizontalDragEnd: _settle,
        child: Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AnimatedBuilder(
                  animation: _open,
                  builder: (context, _) => Visibility(
                    visible: _open.value > 0,
                    maintainState: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final a in widget.actions)
                          _ActionButton(
                            action: a,
                            onTap: (ctx) {
                              _to(false);
                              a.onTap(ctx);
                            },
                            color: a.color ?? c.accent,
                            foreground: c.background,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _open,
              builder: (context, child) =>
                  Transform.translate(offset: Offset(_open.value * _width * (rtl ? 1 : -1), 0), child: child),
              child: Material(
                color: widget.background ?? c.surfaceRaised,
                child: AnimatedBuilder(
                  animation: _open,
                  // While open, a tap on the row only closes it.
                  builder: (context, child) => _open.value > 0
                      ? GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _to(false),
                          child: AbsorbPointer(child: child),
                        )
                      : child!,
                  child: widget.child,
                ),
              ),
            ),
          ],
        ),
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
  Widget build(BuildContext context) => SizedBox(
    width: SwipeRow.actionWidth,
    child: Material(
      color: color,
      child: InkWell(
        key: action.key,
        onTap: () => onTap(context),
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
