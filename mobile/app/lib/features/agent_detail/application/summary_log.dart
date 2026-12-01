import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_clock.dart';
import '../../../core/connection/box_link.dart';
import '../../agents/application/agent_cards.dart';
import '../../agents/domain/agent_card.dart';

/// How many summaries of a tab the app keeps.
const summaryLogLength = 12;

/// The sysop's summaries of each tab seen since the app started, oldest first: the box keeps only the last one, the
/// Lens's timeline shows how a tab got there. Kept for the app's life, never stored.
final summaryLogProvider = NotifierProvider<SummaryLog, Map<String, List<TabSummary>>>(SummaryLog.new);

class SummaryLog extends Notifier<Map<String, List<TabSummary>>> {
  @override
  Map<String, List<TabSummary>> build() {
    ref.listen(boxSnapshotProvider, (_, next) {
      final agents = next.value?.agents;
      if (agents != null) _add(agents);
    });
    final agents = ref.read(boxSnapshotProvider).value?.agents;
    return agents == null ? const {} : _with(const {}, agents);
  }

  void _add(List<wire.Agent> agents) {
    final next = _with(state, agents);
    if (!identical(next, state)) state = next;
  }

  static Map<String, List<TabSummary>> _with(Map<String, List<TabSummary>> log, List<wire.Agent> agents) {
    Map<String, List<TabSummary>>? changed;
    for (final a in agents) {
      final s = a.summary;
      if (s == null) continue;
      final kept = log[a.agentId] ?? const <TabSummary>[];
      if (kept.isNotEmpty && !kept.last.at.isBefore(s.at)) continue; // seen, or older than the last kept
      final list = [...kept, tabSummary(s, a)];
      (changed ??= {...log})[a.agentId] = list.length > summaryLogLength
          ? list.sublist(list.length - summaryLogLength)
          : list;
    }
    return changed ?? log;
  }
}

/// A tab's summaries, oldest first; the last one is the tab's current summary (its `stale` as the box says now).
final tabSummariesProvider = Provider.family<List<TabSummary>, String>((ref, agentId) {
  final log = ref.watch(summaryLogProvider)[agentId] ?? const <TabSummary>[];
  final current = ref.watch(boxSnapshotProvider).value?.agents.where((a) => a.agentId == agentId).firstOrNull;
  final now = current?.summary == null ? null : agentCard(current!).summary;
  if (now == null) return log;
  // The current one from the box (fresh `stale`), after the older ones kept.
  return [...log.where((s) => s.at.isBefore(now.at)), now];
});

/// The box's time now, for the timeline's days (Today, Yesterday).
final timelineNowProvider = Provider<DateTime>((ref) => ref.watch(boxNowProvider));
