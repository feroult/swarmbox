import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sysop_home_provider.dart';

/// Tracks which agent summaries the user has already opened, keyed by `agentId -> summary.at`.
///
/// An agent with a non-stale summary whose timestamp has not been marked seen shows a lilac unread dot on Home and
/// counts toward the pinned Sysop card's `{count} new` badge.
final seenSummariesProvider = NotifierProvider<SeenSummaries, Map<String, DateTime>>(SeenSummaries.new);

class SeenSummaries extends Notifier<Map<String, DateTime>> {
  @override
  Map<String, DateTime> build() => const {};

  void markSeen(String agentId, DateTime? at) {
    if (at == null) return;
    if (state[agentId] == at) return;
    state = {...state, agentId: at};
  }
}

/// The set of agent IDs that currently have an unread summary.
final unreadAgentIdsProvider = Provider<Set<String>>((ref) {
  final home = ref.watch(sysopHomeProvider);
  if (home == null) return const {};
  final seen = ref.watch(seenSummariesProvider);
  return {
    for (final a in home.agents)
      if (a.summary != null && !a.summary!.stale && seen[a.agentId] != a.summary!.at) a.agentId,
  };
});
