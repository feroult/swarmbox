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

  /// What went wrong last: a typed reason the screens word, with the client's technical words as its detail.
  final LinkProblem? problem;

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

/// Why a link is not live, as a reason the screens put in words ([detail] is the client's or the box's own technical
/// words, never translated).
enum LinkProblemKind {
  /// The box answered with an error of its own ([LinkProblem.detail]: `<status> <code>: <message>`).
  boxSaid,

  /// Cloudflare Access wants its sign-in again ([LinkProblem.detail]: why).
  signInAgain,

  /// The box is behind Cloudflare Access, and this link has no sign-in.
  accessRequired,

  /// Cloudflare Access refused the sign-in's token (refreshed at the next read).
  accessRefused,

  /// An answer that is not the box's (a login page, a body that is not JSON).
  unexpected,

  /// Nothing could be reached ([LinkProblem.detail]: the client's error).
  unreachable,

  /// The events socket closed without a reason.
  socketClosed,

  /// Sent, and no answer in time.
  noAnswer,

  /// The box speaks another major of the API ([LinkProblem.boxApi]).
  otherApi,

  /// The box asks for a newer app ([LinkProblem.minApp], [LinkProblem.thisApp]).
  appTooOld,
}

@immutable
final class LinkProblem {
  const LinkProblem(this.kind, {this.detail, this.boxApi, this.minApp, this.thisApp});

  final LinkProblemKind kind;
  final String? detail;
  final String? boxApi;
  final String? minApp;
  final String? thisApp;

  @override
  bool operator ==(Object other) =>
      other is LinkProblem &&
      other.kind == kind &&
      other.detail == detail &&
      other.boxApi == boxApi &&
      other.minApp == minApp &&
      other.thisApp == thisApp;

  @override
  int get hashCode => Object.hash(kind, detail, boxApi, minApp, thisApp);

  /// For logs and a [LinkRefusal]'s message (English, technical): never shown as is.
  @override
  String toString() => [kind.name, ?detail, ?boxApi, ?minApp, ?thisApp].join(': ');
}
