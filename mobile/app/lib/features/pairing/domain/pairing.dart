import 'package:flutter/foundation.dart';

/// Why a pairing did not happen, for screen 01 to say.
enum PairFailure {
  /// The address is not one: nothing was sent.
  badAddress,

  /// The box still wants a pairing code (`code_needed`, `bad_code`: before m-v1 1.8): it needs an update.
  boxTooOld,

  /// Nothing answered at the address.
  unreachable,

  /// Something answered, but not a box with the mobile side open (no `/m/v1`).
  notABox,

  /// Too many tries (`rate_limited`): wait a minute.
  busy,

  /// The Cloudflare sign-in in the browser did not finish (cancelled, or the e-mail is not let in).
  signInUnfinished,

  /// The box refused for another reason.
  refused,

  /// The box has as many phones paired as it keeps (`blocked_action`): one must be unpaired there first.
  full,
}

/// A box of the list on screen 01.
@immutable
final class BoxEntry {
  const BoxEntry({
    required this.boxId,
    required this.name,
    required this.host,
    required this.pairedAt,
    required this.revoked,
    required this.current,
  });

  final String boxId;
  final String name;

  /// Where it is, as a person reads it (`devbox.example.com`, `192.168.1.20:7681`).
  final String host;
  final DateTime pairedAt;

  /// The box unpaired this phone.
  final bool revoked;

  /// The box the app is linked to now.
  final bool current;
}

/// Where screen 01's form is.
@immutable
final class ConnectState {
  const ConnectState({this.busy = false, this.failure, this.detail});

  /// A pairing is on its way.
  final bool busy;

  /// Why the last try failed.
  final PairFailure? failure;

  /// The box's own words about it, when they are what the person needs ([PairFailure.full]).
  final String? detail;
}

/// The platforms the contract names, for the device's default name.
enum DevicePlatform { ios, android, web, linux, other }
