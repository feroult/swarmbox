import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';

/// What a dot says, by the design's classes (design.css `.dot`).
enum SbDot {
  /// Working: bright accent, pulsing (1.4 s).
  working,

  /// Blocked on you or a dialog: amber, pulsing faster (0.95 s).
  blocked,

  /// Done or fine: green.
  done,

  /// Asks you: peach.
  asks,

  /// Nothing going on: dim.
  idle,

  /// An error: red.
  error,
}

/// The 6 pt state dot. It pulses only while something happens (working, blocked) and never under reduced motion
/// (05-design-system: motion).
class SbStateDot extends StatefulWidget {
  const SbStateDot(this.dot, {super.key});

  final SbDot dot;

  /// The faintest a pulsing dot gets, as a share of its colour.
  static const minPulse = 0.55;

  @override
  State<SbStateDot> createState() => _SbStateDotState();
}

class _SbStateDotState extends State<SbStateDot> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this);

  Duration? get _period => switch (widget.dot) {
    SbDot.working => const Duration(milliseconds: 1400),
    SbDot.blocked => const Duration(milliseconds: 950),
    _ => null,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SbStateDot old) {
    super.didUpdateWidget(old);
    if (old.dot != widget.dot) _sync();
  }

  void _sync() {
    final period = _period;
    if (period == null || MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = 0;
      return;
    }
    if (_pulse.duration != period || !_pulse.isAnimating) {
      _pulse
        ..duration = period
        ..repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// Whether the dot is pulsing now.
  @visibleForTesting
  bool get pulsing => _pulse.isAnimating;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final (color, rest) = switch (widget.dot) {
      SbDot.working => (c.accentBright, 1.0),
      SbDot.blocked => (c.warning, 1.0),
      SbDot.done => (c.success, 1.0),
      SbDot.asks => (c.attention, 1.0),
      SbDot.idle => (c.textDim, 0.6),
      SbDot.error => (c.danger, 1.0),
    };
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        // ease-in-out down to [minPulse] at the middle and back. The design breathes down to .3, which on a 6 pt dot
        // reads as gone half of the time (Latte above all): the dot stays readable at every moment.
        final t = _pulse.value;
        final dip = Curves.easeInOut.transform(t < 0.5 ? t * 2 : (1 - t) * 2);
        return Opacity(
          opacity: rest * (1 - (1 - SbStateDot.minPulse) * dip),
          child: SizedBox.square(
            dimension: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
        );
      },
    );
  }
}
