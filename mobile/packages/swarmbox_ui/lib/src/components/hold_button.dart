import 'package:material_ui/material_ui.dart';

import '../theme/sb_theme.dart';
import 'haptic.dart';

/// A button that acts only when held (plan step 2.5: Allow is a hold, never a light tap). Pressing fills it from the
/// left over [hold]; letting go before it is full does nothing; a light tap tells [onTapHint] so the screen can say
/// "hold to allow". A screen reader cannot hold, so its long-press action confirms, and the button says how. With
/// [onHaptic] the hold is felt: a [SbHaptic.selection] tick every [tick] while it fills, and [SbHaptic.heavy] when it
/// confirms.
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
    this.onHaptic,
    this.tick = const Duration(milliseconds: 100),
  });

  /// Touch feedback while held and on the confirm; none without it.
  final SbHapticCallback? onHaptic;

  /// How often the hold ticks.
  final Duration tick;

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
    ..addListener(_ticked)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _ticks = 0;
        widget.onHaptic?.call(SbHaptic.heavy);
        widget.onConfirmed?.call();
        _fill.value = 0;
      }
    });

  /// The ticks felt in this hold so far.
  int _ticks = 0;

  /// One tick for each [SbHoldButton.tick] of the hold filled, while it fills (not while it empties).
  void _ticked() {
    if (widget.onHaptic == null || _fill.status != AnimationStatus.forward) return;
    final due = (_fill.value * widget.hold.inMicroseconds / widget.tick.inMicroseconds).floor();
    if (due > _ticks && _fill.value < 1) {
      _ticks = due;
      widget.onHaptic!(SbHaptic.selection);
    }
  }

  bool get _enabled => widget.onConfirmed != null;

  void _start() {
    if (!_enabled) return;
    _ticks = 0;
    _fill.forward(from: 0);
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // The design's button as it is; the hold darkens it from the left.
                Positioned.fill(
                  child: ColoredBox(color: _enabled ? widget.background : widget.background.withValues(alpha: 0.4)),
                ),
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _fill,
                    builder: (context, _) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: _fill.value,
                      child: ColoredBox(color: widget.fillColor ?? const Color(0x40000000)),
                    ),
                  ),
                ),
                if (widget.borderColor != null)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: widget.borderColor!),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Text(
                    widget.label, // sans 15 · 600, as the design's .btn
                    textAlign: TextAlign.center,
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
