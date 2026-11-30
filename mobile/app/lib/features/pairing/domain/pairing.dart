import 'package:flutter/foundation.dart';

/// Why a pairing did not happen, for screen 01 to say.
enum PairFailure {
  /// The address is not one: nothing was sent.
  badAddress,

  /// The code is wrong, used or ended (`bad_code`): make a new one on the box.
  badCode,

  /// Nothing answered at the address.
  unreachable,

  /// Something answered, but not a box with the mobile side open (no `/m/v1`, or no code open on it).
  notABox,

  /// Too many tries (`rate_limited`): wait a minute.
  busy,

  /// The Cloudflare sign-in in the browser did not finish (cancelled, or the e-mail is not let in).
  signInUnfinished,

  /// The box refused for another reason.
  refused,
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
  const ConnectState({this.busy = false, this.failure});

  /// A pairing is on its way.
  final bool busy;

  /// Why the last try failed.
  final PairFailure? failure;
}

/// The platforms the contract names, for the device's default name.
enum DevicePlatform { ios, android, web, linux, other }
