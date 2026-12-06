import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../domain/agent_card.dart';

/// What each working tab does this second, by its id (`agent.pulse`, 1.6): the last pulse of each, dropped once the
/// tab stops working (or closes), and after [stale] without a new one, so an old line never outlives the work.
final agentPulsesProvider = NotifierProvider<AgentPulses, Map<String, AgentPulse>>(AgentPulses.new);

class AgentPulses extends Notifier<Map<String, AgentPulse>> {
  /// How long a pulse is shown without a new one.
  static const stale = Duration(seconds: 30);

  final Map<String, Timer> _expiry = {};

  @override
  Map<String, AgentPulse> build() {
    final link = ref.watch(boxLinkProvider);
    ref.onDispose(_cancelAll);
    if (link == null) return const {};
    final sub = link.pulses.listen(_onPulse);
    ref.onDispose(() => unawaited(sub.cancel()));
    ref.listen(boxSnapshotProvider, (_, next) {
      final snap = next.value;
      if (snap == null || state.isEmpty) return;
      final working = {
        for (final a in snap.agents)
          if (a.state == wire.AgentState.working) a.agentId,
      };
      final gone = state.keys.where((id) => !working.contains(id)).toList();
      for (final id in gone) {
        _expiry.remove(id)?.cancel();
      }
      if (gone.isNotEmpty) state = {...state}..removeWhere((id, _) => gone.contains(id));
    });
    return const {};
  }

  void _onPulse(wire.AgentPulseFrame frame) {
    final pulse = AgentPulse(label: frame.label, progress: frame.progress);
    if (state[frame.agentId] != pulse) state = {...state, frame.agentId: pulse};
    _expiry.remove(frame.agentId)?.cancel();
    _expiry[frame.agentId] = Timer(stale, () {
      _expiry.remove(frame.agentId);
      state = {...state}..remove(frame.agentId);
    });
  }

  void _cancelAll() {
    for (final t in _expiry.values) {
      t.cancel();
    }
    _expiry.clear();
  }
}
