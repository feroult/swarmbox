import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../agents/application/agent_cards.dart';
import '../domain/closed_tab.dart';

/// A tab as this app last saw it: enough to name it once it has closed, its last summary, and when it went from the
/// box's state ([closedAt], null while it is there).
typedef SeenTab = ({String title, String sprite, String? pinId, String? summary, DateTime? closedAt});

/// Every tab seen since the app started, by its address: a closed tab's Lens still shows its name and sprite.
final seenTabsProvider = NotifierProvider<SeenTabs, Map<String, SeenTab>>(SeenTabs.new);

class SeenTabs extends Notifier<Map<String, SeenTab>> {
  @override
  Map<String, SeenTab> build() {
    ref.listen(boxSnapshotProvider, (_, next) {
      final agents = next.value?.agents;
      if (agents != null) state = _with(state, agents);
    });
    return _with(const {}, ref.read(boxSnapshotProvider).value?.agents ?? const []);
  }

  static Map<String, SeenTab> _with(Map<String, SeenTab> seen, List<wire.Agent> agents) {
    Map<String, SeenTab>? changed;
    final here = <String>{};
    for (final a in agents) {
      here.add(a.agentId);
      final before = seen[a.agentId];
      final tab = (
        title: a.title,
        sprite: spriteOf(a.kind),
        pinId: a.pinId,
        summary: a.summary?.text ?? before?.summary,
        closedAt: null,
      );
      if (before != tab) (changed ??= {...seen})[a.agentId] = tab;
    }
    final now = DateTime.now();
    for (final MapEntry(key: id, value: tab) in seen.entries) {
      if (tab.closedAt == null && !here.contains(id)) {
        (changed ??= {...seen})[id] = (
          title: tab.title,
          sprite: tab.sprite,
          pinId: tab.pinId,
          summary: tab.summary,
          closedAt: now,
        );
      }
    }
    return changed ?? seen;
  }
}

/// The Lens of a tab the box no longer has. Its parked session is found by the pin it had, or by the address itself
/// when a link names the pin.
final closedTabProvider = Provider.family<ClosedTab, String>((ref, agentId) {
  final seen = ref.watch(seenTabsProvider)[agentId];
  final parked = ref.watch(boxSnapshotProvider).value?.parked ?? const <wire.Parked>[];
  final pin = parked.where((p) => p.pinId == (seen?.pinId ?? agentId)).firstOrNull;
  return ClosedTab(
    title: seen?.title ?? pin?.title,
    sprite: seen?.sprite ?? (pin == null ? null : spriteOf(pin.kind)),
    parkedPinId: pin?.pinId,
    summary: seen?.summary,
    closedAt: seen?.closedAt,
  );
});
