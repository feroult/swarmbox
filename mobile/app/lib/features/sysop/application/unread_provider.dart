import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show ReadSyncedFrame, Seq;

import '../../../core/connection/box_link.dart';
import '../../../core/storage/local_cache.dart';
import '../../agents/domain/agent_card.dart';
import 'sysop_home_provider.dart';

/// Tracks which agent summaries the user has already opened, keyed by `agentId -> summary.at`.
///
/// Persisted per box in [localCacheStoreProvider] so reopening the app offline never resets seen summaries to "new",
/// and synced across devices via `read.synced` frames and `snapshot.seenAgents` (1.6).
final seenSummariesProvider = NotifierProvider<SeenSummaries, Map<String, DateTime>>(SeenSummaries.new);

class SeenSummaries extends Notifier<Map<String, DateTime>> {
  String? _boxId;
  Seq? _seenSeq;

  /// Highest journal seq acknowledged locally or via cross-device `read.synced` / snapshot.
  Seq? get seenSeq => _seenSeq;

  @override
  Map<String, DateTime> build() {
    final link = ref.watch(boxLinkProvider);
    final boxId = link?.meta.boxId;
    _boxId = boxId;
    _seenSeq = null;
    if (link != null) {
      final sub = link.readSynced.listen(_onReadSynced);
      ref.onDispose(() => unawaited(sub.cancel()));
    }
    ref.listen(boxSnapshotProvider, (_, next) {
      final snap = next.value;
      if (snap == null) return;
      if (snap.seenSeq != null || (snap.seenAgents != null && snap.seenAgents!.isNotEmpty)) {
        _mergeRemote(snap.seenAgents ?? const {}, snap.seenSeq);
      }
    });
    final initialSnap = ref.read(boxSnapshotProvider).value;
    final initial = <String, DateTime>{};
    if (initialSnap != null) {
      if (initialSnap.seenSeq != null) _seenSeq = initialSnap.seenSeq;
      final remote = initialSnap.seenAgents;
      if (remote != null) {
        for (final e in remote.entries) {
          initial[e.key] = e.value.toUtc();
        }
      }
    }
    if (boxId != null) {
      unawaited(_hydrate(boxId));
    }
    return initial;
  }

  void _onReadSynced(ReadSyncedFrame frame) {
    _mergeRemote(frame.seenAgents, frame.seenSeq);
  }

  void _mergeRemote(Map<String, DateTime> remoteAgents, Seq? remoteSeq) {
    if (remoteSeq != null && (_seenSeq == null || remoteSeq.epoch != _seenSeq!.epoch || remoteSeq.n > _seenSeq!.n)) {
      _seenSeq = remoteSeq;
    }
    if (remoteAgents.isEmpty) return;
    final current = stateOrNull ?? const <String, DateTime>{};
    var changed = false;
    final merged = <String, DateTime>{...current};
    for (final e in remoteAgents.entries) {
      final utc = e.value.toUtc();
      final existing = merged[e.key];
      if (existing == null || utc.isAfter(existing)) {
        merged[e.key] = utc;
        changed = true;
      }
    }
    if (!changed) return;
    state = merged;
    _persist(merged);
  }

  Future<void> _hydrate(String boxId) async {
    final raw = await ref.read(localCacheStoreProvider).read(seenSummariesCacheKey(boxId));
    if (!ref.mounted || _boxId != boxId || raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return;
      final loaded = <String, DateTime>{};
      for (final e in decoded.entries) {
        if (e.value is String) {
          loaded[e.key] = DateTime.parse(e.value! as String).toUtc();
        }
      }
      if (loaded.isEmpty) return;
      final merged = <String, DateTime>{...loaded};
      for (final e in state.entries) {
        final existing = merged[e.key];
        if (existing == null || e.value.isAfter(existing)) {
          merged[e.key] = e.value;
        }
      }
      state = merged;
    } on Object {
      // Ignore corrupted cache entry.
    }
  }

  void markSeen(String agentId, DateTime? at) {
    final link = ref.read(boxLinkProvider);
    final headSeq = ref.read(boxSnapshotProvider).value?.headSeq ?? link?.snapshot?.headSeq;
    if (at != null) {
      final utc = at.toUtc();
      final existing = state[agentId];
      if (existing == null || utc.isAfter(existing)) {
        final next = {...state, agentId: utc};
        state = next;
        _persist(next);
      }
    }
    if (link != null && headSeq != null) {
      _seenSeq = headSeq;
      link.ack(headSeq);
    }
  }

  void _persist(Map<String, DateTime> map) {
    final boxId = _boxId;
    if (boxId == null) return;
    unawaited(
      ref
          .read(localCacheStoreProvider)
          .write(
            seenSummariesCacheKey(boxId),
            jsonEncode({for (final e in map.entries) e.key: e.value.toUtc().toIso8601String()}),
          ),
    );
  }
}

/// Persists the last "While you were away" catch-up list per box so reopening the app offline keeps it intact.
final catchUpProvider = NotifierProvider<CatchUpNotifier, List<AgentCard>>(CatchUpNotifier.new);

class CatchUpNotifier extends Notifier<List<AgentCard>> {
  String? _boxId;

  @override
  List<AgentCard> build() {
    final boxId = ref.watch(boxLinkProvider.select((l) => l?.meta.boxId));
    _boxId = boxId;
    if (boxId != null) {
      unawaited(_hydrate(boxId));
    }
    return const [];
  }

  Future<void> _hydrate(String boxId) async {
    final raw = await ref.read(localCacheStoreProvider).read(catchUpCacheKey(boxId));
    if (!ref.mounted || _boxId != boxId || raw == null || state.isNotEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<Object?>) return;
      final loaded = [
        for (final item in decoded)
          if (item is Map<String, Object?>) AgentCard.fromJson(item),
      ].where((a) => a.summary != null).toList();
      if (loaded.isNotEmpty) state = loaded;
    } on Object {
      // Ignore corrupted cache entry.
    }
  }

  void save(List<AgentCard> agents) {
    state = List.unmodifiable(agents);
    final boxId = _boxId;
    if (boxId != null) {
      unawaited(
        ref
            .read(localCacheStoreProvider)
            .write(catchUpCacheKey(boxId), jsonEncode([for (final a in agents) a.toJson()])),
      );
    }
  }

  void clear() {
    state = const [];
    final boxId = _boxId;
    if (boxId != null) {
      unawaited(ref.read(localCacheStoreProvider).delete(catchUpCacheKey(boxId)));
    }
  }
}

/// The set of agent IDs that currently have an unread summary.
final unreadAgentIdsProvider = Provider<Set<String>>((ref) {
  final home = ref.watch(sysopHomeProvider);
  if (home == null) return const {};
  final seen = ref.watch(seenSummariesProvider);
  return {
    for (final a in home.agents)
      if (a.summary != null &&
          !a.summary!.stale &&
          (seen[a.agentId] == null || seen[a.agentId]!.isBefore(a.summary!.at.toUtc())))
        a.agentId,
  };
});
