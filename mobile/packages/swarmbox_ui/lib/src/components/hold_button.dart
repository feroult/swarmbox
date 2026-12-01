import 'package:material_ui/material_ui.dart';

import '../theme/sb_theme.dart';

/// A button that acts only when held (plan step 2.5: Allow is a hold, never a light tap). Pressing fills it from the
/// left over [hold]; letting go before it is full does nothing; a light tap tells [onTapHint] so the screen can say
/// "hold to allow". A screen reader cannot hold, so its long-press action confirms, and the button says how.
class SbHoldButton extends StatefulWidget {
  const SbHoldButton({
    super.key,
    required this.label,
    required this.hint,
    required this.background,
    required this.foreground,
    this.onConfirmed,
    this.onTapHint,
    this.hold = const Duration(milliseconds: 700),
    this.fillColor,
    this.borderColor,
  });

  /// The colour that fills it while held (the gold prototype's `.btn-hold .fill`); a shade of [background] without it.
  final Color? fillColor;

  /// An outline (`.btn-hold`'s accent line).
  final Color? borderColor;

  final String label;

  /// What it takes, in words (`Hold to allow`): the screen reader's hint.
  final String hint;
  final Color background;
  final Color foreground;
  final VoidCallback? onConfirmed;
  final VoidCallback? onTapHint;
  final Duration hold;

  @override
  State<SbHoldButton> createState() => _SbHoldButtonState();
}

class _SbHoldButtonState extends State<SbHoldButton> with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(vsync: this, duration: widget.hold)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onConfirmed?.call();
        _fill.value = 0;
      }
    });

  bool get _enabled => widget.onConfirmed != null;

  void _start() {
    if (_enabled) _fill.forward(from: 0);
  }

  void _cancel() {
    if (_fill.isAnimating) _fill.reverse();
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fg = _enabled ? widget.foreground : widget.foreground.withValues(alpha: 0.5);
    return Semantics(
      // Its own node: without it the label merged with the conversation around it (found on the web, where a screen
      // reader read the whole turn as the button).
      container: true,
      button: true,
      enabled: _enabled,
      label: widget.label,
      hint: widget.hint,
      onLongPress: widget.onConfirmed,
      excludeSemantics: true,
      // Raw pointers, not gesture recognizers: a hold must not lose to the long-press recognizer, which would cancel it.
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _start(),
        onPointerUp: (_) {
          if (_fill.isAnimating || (_fill.value > 0 && _fill.value < 1)) {
            final short = _fill.value < 0.25;
            _cancel();
            if (short) widget.onTapHint?.call();
          }
        },
        onPointerCancel: (_) => _cancel(),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 44,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // The design's button as it is; the hold darkens it from the left.
                ColoredBox(color: _enabled ? widget.background : widget.background.withValues(alpha: 0.4)),
                AnimatedBuilder(
                  animation: _fill,
                  builder: (context, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _fill.value,
                    child: ColoredBox(color: widget.fillColor ?? const Color(0x40000000)),
                  ),
                ),
                if (widget.borderColor != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: widget.borderColor!),
                    ),
                  ),
                Center(
                  child: Text(
                    widget.label, // sans 15 · 600, as the design's .btn
                    style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600, color: fg),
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
