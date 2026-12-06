import 'package:flutter/foundation.dart';

/// Where the app's link to its box is, for the screens (02's state machine, named as a person reads it).
enum ConnectionHealth {
  /// The first state is on its way.
  connecting,

  /// The box is followed live.
  live,

  /// The link was lost and tries again; the state on screen is the last one seen.
  reconnecting,

  /// Something in front of the box asks for a login (a Cloudflare Access page): stopped until "Try again".
  needsLogin,

  /// The box and this app do not speak the same API: stopped.
  incompatible,
}

/// What kind of box the link reaches.
enum ConnectionSource { paired, demo, studio }

/// The connection's diagnostics (Settings → Connection, or a tap on screen 04's head).
@immutable
final class ConnectionInfo {
  const ConnectionInfo({
    required this.health,
    required this.source,
    required this.boxName,
    required this.since,
    this.address,
    this.deviceId,
    this.apiVersion,
    this.boxVersion,
    this.headSeq,
    this.lastLive,
    this.problem,
    this.retryIn,
    this.canSignIn = false,
  });

  final ConnectionHealth health;
  final ConnectionSource source;
  final String boxName;

  /// Since when it is in [health].
  final DateTime since;

  /// Where the box is (`devbox.example.com`), for a paired box.
  final String? address;

  /// This phone's id for the box (what `swarmbox mobile devices` lists).
  final String? deviceId;
  final String? apiVersion;
  final String? boxVersion;

  /// The journal's head the app is at (`<epoch>:<n>`).
  final String? headSeq;

  /// When the box was last followed live.
  final DateTime? lastLive;

  /// What went wrong last: a reason the screen words, with the client's technical words.
  final ConnectionProblem? problem;

  /// When the next try is, while reconnecting.
  final Duration? retryIn;

  /// "Sign-in needed" is solved by the app: the Cloudflare Access login in the browser (plan D-m).
  final bool canSignIn;

  /// Stopped until the person tries again.
  bool get halted => health == ConnectionHealth.needsLogin || health == ConnectionHealth.incompatible;
}

/// Why the link is not live (core's `LinkProblemKind`, named for the screens; `linkProblem` in the ARB words each).
enum ConnectionProblemKind {
  boxSaid,
  signInAgain,
  accessRequired,
  accessRefused,
  unexpected,
  unreachable,
  socketClosed,
  noAnswer,
  otherApi,
  appTooOld,
}

/// The last problem of the link: its [kind], and the technical words and versions that go with it.
@immutable
final class ConnectionProblem {
  const ConnectionProblem(this.kind, {this.detail, this.boxApi, this.minApp, this.thisApp});

  final ConnectionProblemKind kind;

  /// The client's or the box's own words (`403 forbidden: …`, a socket error): shown as they are.
  final String? detail;
  final String? boxApi;
  final String? minApp;
  final String? thisApp;
}
