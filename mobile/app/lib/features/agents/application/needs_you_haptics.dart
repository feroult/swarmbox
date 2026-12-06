import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/feedback/haptics.dart';
import 'agent_cards.dart';

/// The tabs that need you now (blocked or failed), by id; empty without a box.
final agentsNeedingYouProvider = Provider<Set<String>>((ref) {
  final snapshot = ref.watch(boxSnapshotProvider).value;
  return {
    for (final a in snapshot?.agents ?? const <wire.Agent>[])
      if (agentCard(a).needsYou) a.agentId,
  };
});

/// A tab that comes to need you (blocked, failed) while the app is in front is felt, the way a notification is (mobile
/// plan M21): the app listens to this from its start. The tabs already needing you when the state first arrives (or
/// when the box changes) are not new; in the background a notification says it instead.
final needsYouHapticsProvider = Provider<void>((ref) {
  Set<String>? known;
  ref.listen<Set<String>>(agentsNeedingYouProvider, (_, next) {
    if (ref.read(boxSnapshotProvider).value == null) {
      known = null;
      return;
    }
    final before = known;
    known = next;
    if (before == null) return;
    final inFront = (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;
    if (next.difference(before).isNotEmpty && inFront) ref.read(hapticsProvider).notify();
  }, fireImmediately: true);
  ref.listen(boxLinkProvider, (_, _) => known = null);
});
