import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../sprites/sprite.dart';
import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'state_dot.dart';

/// An agent on the sysop's rail (design.css `.acard`, screen 04): its sprite, its name, its state.
///
/// The gestures of 05-design-system: a **tap points** at it (the target of what you say next) and a **double tap
/// opens** it. Flutter delays a single tap by the double-tap timeout, so the tile answers at once on touch-down (it
/// darkens) and points when the timeout has passed. A **long press** asks for its quick actions. With a screen reader
/// (`accessibleNavigation`), activating it opens it, and pointing and opening are named actions.
class SbAgentTile extends StatefulWidget {
  const SbAgentTile({
    super.key,
    required this.sprite,
    required this.name,
    required this.status,
    required this.dot,
    required this.semanticsLabel,
    required this.pointLabel,
    required this.openLabel,
    this.pointed = false,
    this.onPoint,
    this.onOpen,
    this.onLongPress,
  });

  /// The sprite's id (claude, agy, shell, …).
  final String sprite;
  final String name;

  /// The state in words: `working 83%`, `blocked`, `done`.
  final String status;
  final SbDot dot;

  /// Whether it is the target of what you say next (a 1 pt accent line inside).
  final bool pointed;

  /// What a screen reader says: name, agent, state, branch.
  final String semanticsLabel;

  /// The names of the two actions for a screen reader ("Point at", "Open").
  final String pointLabel;
  final String openLabel;

  final VoidCallback? onPoint;
  final VoidCallback? onOpen;
  final VoidCallback? onLongPress;

  /// The design's width.
  static const width = 152.0;

  @override
  State<SbAgentTile> createState() => _SbAgentTileState();
}

class _SbAgentTileState extends State<SbAgentTile> {
  bool _pressed = false;

  void _press(bool down) {
    if (_pressed != down) setState(() => _pressed = down);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final reader = MediaQuery.accessibleNavigationOf(context);
    final tone = switch (widget.dot) {
      SbDot.blocked => c.warning,
      SbDot.working => c.accentBright,
      SbDot.done => c.success,
      SbDot.asks => c.attention,
      SbDot.error => c.danger,
      SbDot.idle => c.textDim,
    };
    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      width: SbAgentTile.width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _pressed ? c.surfaceHover : c.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: widget.pointed ? c.accent : const Color(0x00000000), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SbSprite(widget.sprite),
          const SizedBox(height: 10),
          Text(
            widget.name, // mono 12.5/16 · 700
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SbTheme.mono(fontSize: 12.5, height: 16 / 12.5, fontWeight: FontWeight.w700, color: c.text),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 16,
            child: Row(
              children: [
                SbStateDot(widget.dot),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.status, // mono 11, the state's colour
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: tone),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      button: true,
      selected: widget.pointed,
      label: widget.semanticsLabel,
      onTap: reader ? widget.onOpen : widget.onPoint,
      customSemanticsActions: {
        if (widget.onPoint != null) CustomSemanticsAction(label: widget.pointLabel): widget.onPoint!,
        if (widget.onOpen != null) CustomSemanticsAction(label: widget.openLabel): widget.onOpen!,
      },
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: reader ? widget.onOpen : widget.onPoint,
          onDoubleTap: reader ? null : widget.onOpen,
          onLongPress: widget.onLongPress,
          child: tile,
        ),
      ),
    );
  }
}
