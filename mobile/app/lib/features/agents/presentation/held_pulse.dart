import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/agent_card.dart';

/// Builds with an agent's live pulse, and keeps showing the last one for [grace] when it lapses while the agent still
/// works (M83): a box whose ticks come further apart than the pulse lives, or a moment between two runs, no longer
/// fades the line back to the summary and forward again. When the agent stops working the pulse goes at once: that is
/// news, not a lapse.
class HeldPulse extends StatefulWidget {
  const HeldPulse({super.key, required this.pulse, required this.working, required this.builder, this.grace = hold});

  /// How long the last pulse stays after it lapses.
  static const hold = Duration(seconds: 8);

  final AgentPulse? pulse;

  /// Whether the agent works now (only then is a lapsed pulse held).
  final bool working;
  final Duration grace;
  final Widget Function(BuildContext context, AgentPulse? shown) builder;

  @override
  State<HeldPulse> createState() => _HeldPulseState();
}

class _HeldPulseState extends State<HeldPulse> {
  AgentPulse? _held;
  Timer? _timer;

  @override
  void didUpdateWidget(covariant HeldPulse old) {
    super.didUpdateWidget(old);
    if (widget.pulse != null || !widget.working) {
      _drop();
    } else if (old.pulse != null && _held == null) {
      _held = old.pulse;
      _timer = Timer(widget.grace, () {
        if (mounted) setState(_drop);
      });
    }
  }

  void _drop() {
    _timer?.cancel();
    _timer = null;
    _held = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.pulse ?? (widget.working ? _held : null));
}
