import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show Approval;

import '../../../core/connection/box_link.dart';
import '../../../core/feedback/haptics.dart';

/// The approvals held for you now, by id (the box's `pending.approvals`); empty without a box.
final heldApprovalIdsProvider = Provider<Set<String>>((ref) {
  final snapshot = ref.watch(boxSnapshotProvider).value;
  return {for (final a in snapshot?.pending.approvals ?? const <Approval>[]) a.approvalId};
});

/// An approval arriving while the app is in front is felt, the way a notification is (mobile plan M11): the app
/// listens to this from its start. The approvals already there when the state first arrives (or when the box
/// changes) are not new, and nothing is felt in the background, where a notification says it instead.
final approvalHapticsProvider = Provider<void>((ref) {
  Set<String>? known;
  ref.listen<Set<String>>(heldApprovalIdsProvider, (_, next) {
    if (ref.read(boxSnapshotProvider).value == null) {
      known = null; // no state yet: what the first one holds is not new
      return;
    }
    final before = known;
    known = next;
    if (before == null) return;
    final arrived = next.difference(before).isNotEmpty;
    final inFront = (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;
    if (arrived && inFront) ref.read(hapticsProvider).notify();
  }, fireImmediately: true);
  ref.listen(boxLinkProvider, (_, _) => known = null);
});
