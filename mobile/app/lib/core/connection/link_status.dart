import 'package:flutter/foundation.dart';

/// Where a link to a box is (02, "The connection layer"): reaching it, following it live, following it again after the
/// socket was lost, or stopped until the person acts (a login in front of the box, a box this app does not speak).
enum LinkHealth {
  /// The first state is on its way.
  connecting,

  /// The box is followed live.
  live,

  /// The socket was lost: the last state stays on screen, marked, and the link tries again.
  degraded,

  /// Something in front of the box asks for a login the app cannot give (a Cloudflare Access page): no retry until the
  /// person tries again (03, "Transport": never a retry storm).
  needsLogin,

  /// The box speaks another major of the API, or asks for a newer app: no retry.
  incompatible,
}

/// A link's state, for the head of screen 04 and the connection's diagnostics.
@immutable
final class LinkStatus {
  const LinkStatus(this.health, {required this.since, this.lastLive, this.problem, this.retryIn});

  final LinkHealth health;

  /// Since when it is in [health].
  final DateTime since;

  /// When the box was last followed live (the age of the state on screen).
  final DateTime? lastLive;

  /// What went wrong last, as the client said it (diagnostics, in English: not translated).
  final String? problem;

  /// When the next try is, while degraded.
  final Duration? retryIn;

  /// Stopped until the person tries again.
  bool get halted => health == LinkHealth.needsLogin || health == LinkHealth.incompatible;

  @override
  bool operator ==(Object other) =>
      other is LinkStatus &&
      other.health == health &&
      other.since == since &&
      other.lastLive == lastLive &&
      other.problem == problem &&
      other.retryIn == retryIn;

  @override
  int get hashCode => Object.hash(health, since, lastLive, problem, retryIn);
}
