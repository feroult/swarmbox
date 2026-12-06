import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_clock.dart';
import '../../../core/connection/box_link.dart';
import '../../../core/storage/local_cache.dart';
import '../../agents/application/agent_cards.dart';
import '../../agents/domain/agent_card.dart';

/// How many summaries of a tab the app keeps.
const summaryLogLength = 12;

/// The sysop's summaries of each tab seen since the app started, oldest first: the box keeps only the last one, the
/// Lens's timeline shows how a tab got there. Persisted per box in [localCacheStoreProvider] for offline viewing.
final summaryLogProvider = NotifierProvider<SummaryLog, Map<String, List<TabSummary>>>(SummaryLog.new);

class SummaryLog extends Notifier<Map<String, List<TabSummary>>> {
  String? _boxId;

  @override
  Map<String, List<TabSummary>> build() {
    final boxId = ref.watch(boxLinkProvider.select((l) => l?.meta.boxId));
    _boxId = boxId;
    if (boxId != null) {
      unawaited(_hydrate(boxId));
    }
    ref.listen(boxSnapshotProvider, (_, next) {
      final agents = next.value?.agents;
      if (agents != null) _add(agents);
    });
    final agents = ref.read(boxSnapshotProvider).value?.agents;
    final initial = agents == null ? const <String, List<TabSummary>>{} : _with(const {}, agents);
    if (boxId != null && initial.isNotEmpty) {
      unawaited(_persist(boxId, initial));
    }
    return initial;
  }

  Future<void> _hydrate(String boxId) async {
    final raw = await ref.read(localCacheStoreProvider).read(summaryLogCacheKey(boxId));
    if (!ref.mounted || _boxId != boxId || raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return;
      final loaded = <String, List<TabSummary>>{};
      for (final e in decoded.entries) {
        if (e.value is! List<Object?>) continue;
        final list = [
          for (final item in e.value! as List<Object?>)
            if (item is Map<String, Object?>) TabSummary.fromJson(item),
        ];
        if (list.isNotEmpty) loaded[e.key] = list;
      }
      if (loaded.isEmpty) return;
      final merged = <String, List<TabSummary>>{...loaded};
      for (final e in state.entries) {
        final combined = <DateTime, TabSummary>{
          for (final s in merged[e.key] ?? const <TabSummary>[]) s.at.toUtc(): s,
          for (final s in e.value) s.at.toUtc(): s,
        };
        final sorted = combined.values.toList()..sort((a, b) => a.at.compareTo(b.at));
        merged[e.key] = sorted.length > summaryLogLength ? sorted.sublist(sorted.length - summaryLogLength) : sorted;
      }
      state = merged;
    } on Object {
      // Ignore corrupted cache entry.
    }
  }

  void _add(List<wire.Agent> agents) {
    final next = _with(state, agents);
    if (!identical(next, state)) {
      state = next;
      final boxId = _boxId;
      if (boxId != null) unawaited(_persist(boxId, next));
    }
  }

  Future<void> _persist(String boxId, Map<String, List<TabSummary>> log) => ref
      .read(localCacheStoreProvider)
      .write(
        summaryLogCacheKey(boxId),
        jsonEncode({
          for (final e in log.entries) e.key: [for (final s in e.value) s.toJson()],
        }),
      );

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
  if (now == null) return foldRepeats(log);
  // The current one from the box (fresh `stale`), after the older ones kept.
  return foldRepeats([...log.where((s) => s.at.isBefore(now.at)), now]);
});

/// [summaries] with each run of consecutive identical words folded into its newest: the sysop said nothing new, so the
/// timeline says it once, with the latest time and state (a stale one keeps its "moved on since").
List<TabSummary> foldRepeats(List<TabSummary> summaries) {
  final out = <TabSummary>[];
  for (final s in summaries) {
    if (out.isNotEmpty && out.last.text.trim() == s.text.trim()) {
      out[out.length - 1] = s;
    } else {
      out.add(s);
    }
  }
  return out.length == summaries.length ? summaries : out;
}

/// The box's time now, for the timeline's days (Today, Yesterday).
final timelineNowProvider = Provider<DateTime>((ref) => ref.watch(boxNowProvider));
