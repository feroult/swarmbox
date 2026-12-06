import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_link.dart';
import '../../agent_detail/application/closed_tab.dart';
import '../../agents/application/agent_cards.dart';
import '../domain/tab_refs.dart';

/// The tabs the sysop's words may name: the box's, live, then those this app saw and the box no longer has (a closed
/// tab's chip is dimmed, and still opens its Lens).
final refTabsProvider = Provider<List<RefTab>>((ref) {
  final agents = ref.watch(boxSnapshotProvider).value?.agents ?? const [];
  final seen = ref.watch(seenTabsProvider);
  final live = {for (final a in agents) a.agentId};
  return [
    for (final a in agents) RefTab(address: a.agentId, name: a.title, sprite: spriteOf(a.kind)),
    for (final e in seen.entries)
      if (!live.contains(e.key)) RefTab(address: e.key, name: e.value.title, sprite: e.value.sprite, live: false),
  ];
});
