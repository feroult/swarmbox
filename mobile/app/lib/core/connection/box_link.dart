import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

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

/// The app's way to one box: its state, live, and the commands a person sends. Wave 3 brings the real link (the
/// `/m/v1` client); until then, and in the demo mode for good, a [BoxLink] is the in-memory fake box.
abstract interface class BoxLink {
  /// What the screens say about where the box's state comes from.
  LinkKind get kind;

  BoxMeta get meta;

  /// The state now; null until the first one arrives.
  Snapshot? get snapshot;

  /// Every new state, as events arrive.
  Stream<Snapshot> get changes;

  /// Allows or cancels a held action. Throws a [LinkRefusal] when the box refuses.
  Future<void> decide(String approvalId, {required bool allow});

  /// Answers a question by one of its options, or in words.
  Future<void> answer(String questionId, {int? option, String? text});

  /// Sends a goal to the sysop.
  Future<Goal> sendGoal(String text, {String? targetAgentId});

  Future<void> close();
}

/// The box the app is linked to, or null before one is paired (overridden at start: main.dart).
final boxLinkProvider = Provider<BoxLink?>((ref) => null);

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
