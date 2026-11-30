import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'known_boxes.dart';
import 'link_status.dart';
import 'paired_link.dart';

/// The box refused a command, with its own error code (04 §4.1: `approval_expired`, `no_such_approval`, …). Every
/// [BoxLink] reports refusals this way, whatever its transport.
final class LinkRefusal implements Exception {
  const LinkRefusal(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'LinkRefusal($code: $message)';
}

/// Where a link's box comes from, as the head of screen 04 marks it.
enum LinkKind {
  /// A paired box, through `/m/v1`: no mark.
  box,

  /// The demo box, in memory: DEMO.
  demo,

  /// The Web Studio's own state, read-only, before `/m/v1` (plan D-l): READ-ONLY.
  studio,
}

/// The app's way to one box: its state, live, and the commands a person sends: a paired box ([PairedLink]), the demo
/// box in memory, or the Studio bridge.
abstract interface class BoxLink {
  /// What the screens say about where the box's state comes from.
  LinkKind get kind;

  BoxMeta get meta;

  /// The state now; null until the first one arrives.
  Snapshot? get snapshot;

  /// Every new state, as events arrive.
  Stream<Snapshot> get changes;

  /// Where the link is (02's state machine): live, degraded, stopped until the person acts.
  LinkStatus get status;

  /// Every new [status].
  Stream<LinkStatus> get statusChanges;

  /// The app is back in the foreground, or the network changed: try again now rather than at the backoff's time.
  void wake();

  /// After needsLogin or incompatible: try again (the person asked).
  Future<void> retry();

  /// Allows or cancels a held action. Throws a [LinkRefusal] when the box refuses.
  Future<void> decide(String approvalId, {required bool allow});

  /// Answers a question by one of its options, or in words.
  Future<void> answer(String questionId, {int? option, String? text});

  /// Sends a goal to the sysop.
  Future<Goal> sendGoal(String text, {String? targetAgentId});

  Future<void> close();
}

/// The box the app is linked to: the current paired box, or null before one is paired (the demo and the Studio bridge
/// override it at start: main.dart).
final boxLinkProvider = Provider<BoxLink?>((ref) {
  // The link follows who the box is, not what rotates (its Access refresh token is kept apart: known_boxes.dart).
  final current = ref.watch(knownBoxesProvider.select((k) => k.value?.current));
  if (current == null) return null;
  final box = current;
  final known = ref.read(knownBoxesProvider.notifier);
  final access = box.access;
  final link = PairedLink(
    box.pairing,
    gate: access == null
        ? null
        : AccessGate(
            access,
            loadRefreshToken: () => known.accessRefresh(box.boxId),
            onRefreshToken: (token) => unawaited(known.keepAccessRefresh(box.boxId, token)),
          ),
    onRevoked: () => unawaited(known.markRevoked(box.boxId)),
  );
  ref.onDispose(link.close);
  return link;
});

/// The linked box's [LinkStatus], live; null without a box.
final boxLinkStatusProvider = StreamProvider<LinkStatus?>((ref) async* {
  final link = ref.watch(boxLinkProvider);
  if (link == null) {
    yield null;
    return;
  }
  yield link.status;
  yield* link.statusChanges;
});

/// Whether the app knows yet if it has a box: false while the paired boxes load (a blank start, not a flash of Connect).
final boxLinkSettledProvider = Provider<bool>((ref) {
  final overridden = ref.watch(boxLinkProvider) != null;
  return overridden || !ref.watch(knownBoxesProvider).isLoading;
});

/// The linked box's state, live; null without a box.
final boxSnapshotProvider = StreamProvider<Snapshot?>((ref) async* {
  final link = ref.watch(boxLinkProvider);
  if (link == null) {
    yield null;
    return;
  }
  final first = link.snapshot;
  if (first != null) yield first;
  yield* link.changes;
});
