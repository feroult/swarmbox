import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:swarmbox_client/swarmbox_client.dart';

import '../storage/local_cache.dart';
import 'access.dart';

/// A box this phone is paired with, as the phone keeps it: where it is, who the phone is to it, and the device key
/// (its private scalar, which is why the list lives in the platform's secure storage: 09-skeleton, decision 24).
@immutable
final class KnownBox {
  const KnownBox({
    required this.base,
    required this.boxId,
    required this.deviceId,
    required this.privateHex,
    required this.name,
    required this.pairedAt,
    this.revoked = false,
    this.access,
    this.deviceName,
  });

  factory KnownBox.fromJson(Map<String, Object?> json) => KnownBox(
    base: Uri.parse(json['base']! as String),
    boxId: json['box_id']! as String,
    deviceId: json['device_id']! as String,
    privateHex: json['private_key']! as String,
    name: json['name']! as String,
    pairedAt: DateTime.parse(json['paired_at']! as String),
    revoked: json['revoked'] == true,
    access: json['access'] is Map<String, Object?>
        ? AccessClient.fromJson(json['access']! as Map<String, Object?>)
        : null,
    deviceName: json['device_name'] as String?,
  );

  factory KnownBox.of(Pairing pairing, {required DateTime pairedAt, AccessClient? access, String? deviceName}) =>
      KnownBox(
        base: pairing.base,
        boxId: pairing.boxId,
        deviceId: pairing.deviceId,
        privateHex: pairing.key.privateHex,
        name: pairing.name,
        pairedAt: pairedAt,
        access: access,
        deviceName: deviceName,
      );

  /// `https://<host>/m/v1`.
  final Uri base;
  final String boxId;
  final String deviceId;
  final String privateHex;
  final String name;
  final DateTime pairedAt;

  /// The box unpaired this phone (`device_revoked`): kept in the list to say so, never used again.
  final bool revoked;

  /// This app as a client of the Cloudflare Access in front of the box (plan D-m), when there is one. Its refresh token
  /// is kept apart ([accessRefreshKey]): it rotates every few minutes, and this record should not.
  final AccessClient? access;

  /// The name this device gave itself for the box (what `swarmbox mobile devices` lists); null for a pairing kept
  /// before the app remembered it.
  final String? deviceName;

  Pairing get pairing =>
      Pairing(base: base, boxId: boxId, deviceId: deviceId, key: DeviceKey.fromPrivateHex(privateHex), name: name);

  KnownBox asRevoked() => KnownBox(
    base: base,
    boxId: boxId,
    deviceId: deviceId,
    privateHex: privateHex,
    name: name,
    pairedAt: pairedAt,
    revoked: true,
    access: access,
    deviceName: deviceName,
  );

  @override
  bool operator ==(Object other) =>
      other is KnownBox &&
      other.base == base &&
      other.boxId == boxId &&
      other.deviceId == deviceId &&
      other.privateHex == privateHex &&
      other.name == name &&
      other.pairedAt == pairedAt &&
      other.revoked == revoked &&
      other.deviceName == deviceName &&
      jsonEncode(other.access?.toJson()) == jsonEncode(access?.toJson());

  @override
  int get hashCode =>
      Object.hash(base, boxId, deviceId, privateHex, name, pairedAt, revoked, deviceName, jsonEncode(access?.toJson()));

  /// This record with [client] as its Access client.
  KnownBox withAccess(AccessClient client) => KnownBox(
    base: base,
    boxId: boxId,
    deviceId: deviceId,
    privateHex: privateHex,
    name: name,
    pairedAt: pairedAt,
    revoked: revoked,
    access: client,
    deviceName: deviceName,
  );

  Map<String, Object?> toJson() => {
    'base': base.toString(),
    'box_id': boxId,
    'device_id': deviceId,
    'private_key': privateHex,
    'name': name,
    'paired_at': pairedAt.toUtc().toIso8601String(),
    'revoked': revoked,
    if (access != null) 'access': access!.toJson(),
    if (deviceName != null) 'device_name': deviceName,
  };
}

/// The boxes this phone knows, and the one it is linked to.
@immutable
final class KnownBoxes {
  const KnownBoxes(this.boxes, {this.currentId});

  static const none = KnownBoxes([]);

  final List<KnownBox> boxes;
  final String? currentId;

  /// The box the app is linked to: the chosen one, if it is still paired.
  KnownBox? get current {
    for (final b in boxes) {
      if (b.boxId == currentId && !b.revoked) return b;
    }
    return null;
  }
}

/// Where the list is kept (one value, JSON), and the secrets kept beside it by key (each box's Access refresh token).
abstract interface class PairingStore {
  Future<String?> read();
  Future<void> write(String value);

  Future<String?> readKey(String key);

  /// Writes [value] at [key], or removes it when null.
  Future<void> writeKey(String key, String? value);
}

/// Where a box's Access refresh token is kept.
String accessRefreshKey(String boxId) => 'swarmbox.access.$boxId.v1';

/// The platform's secure storage: the Keychain on iOS, the Android Keystore's encryption on Android, an encrypted
/// local storage on the web (the dev preview only).
final class SecurePairingStore implements PairingStore {
  const SecurePairingStore();

  static const _key = 'swarmbox.known_boxes.v1';
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<String?> readKey(String key) => _storage.read(key: key);

  @override
  Future<void> writeKey(String key, String? value) =>
      value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value);
}

/// For the tests.
final class MemoryPairingStore implements PairingStore {
  MemoryPairingStore([this.value]);

  String? value;
  final Map<String, String> keys = {};

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;

  @override
  Future<String?> readKey(String key) async => keys[key];

  @override
  Future<void> writeKey(String key, String? value) async => value == null ? keys.remove(key) : keys[key] = value;
}

final pairingStoreProvider = Provider<PairingStore>((ref) => const SecurePairingStore());

/// What the box accepts as a device's name (`pair-request`, the gateway's `SHOWN_NAME`): no control or format character
/// (a cursor move, a bidi override), trimmed, at most 64 code points. Empty when nothing is left.
String shownDeviceName(String typed) {
  final shown = typed.replaceAll(RegExp(r'[\p{Cc}\p{Cf}]', unicode: true), '').trim();
  return String.fromCharCodes(shown.runes.take(deviceNameMax)).trim();
}

/// Every key the phone keeps offline for a box: its `swarmbox.cache.<box>.*` (local_cache.dart).
List<String> boxCacheKeys(String boxId) => [
  snapshotCacheKey(boxId),
  seenSummariesCacheKey(boxId),
  summaryLogCacheKey(boxId),
  catchUpCacheKey(boxId),
];

/// The longest device name the box accepts, in code points.
const deviceNameMax = 64;

/// How a phone pairs: the client's [pairDevice] (a test gives a fake one).
typedef PairFunction = Future<Pairing> Function(
  Uri base, {
  required String deviceName,
  required String platform,
  HeadersProvider? gate,
});

final pairFunctionProvider = Provider<PairFunction>((ref) => pairDevice);

/// This phone's platform as the contract names it (`pair-request`).
String contractPlatform() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'ios',
    TargetPlatform.android => 'android',
    TargetPlatform.linux => 'linux',
    _ => 'other',
  };
}

/// The `/m/v1` root of what a person typed: `devbox.example.com`, `http://192.168.1.20:7681`, or the whole root.
/// Without a scheme, `https`, except for a local address (localhost, an IP, `.local`), which a box serves on http.
Uri? boxApiBase(String typed) {
  final text = typed.trim();
  if (text.isEmpty || text.contains(' ')) return null;
  final withScheme = text.contains('://') ? text : '${_isLocal(text) ? 'http' : 'https'}://$text';
  final Uri uri;
  try {
    uri = Uri.parse(withScheme);
  } on FormatException {
    return null;
  }
  if (!(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) return null;
  var path = uri.path.replaceAll(RegExp(r'/+$'), '');
  if (!path.endsWith('/m/v1')) path = '$path/m/v1';
  return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null, path: path);
}

bool _isLocal(String text) {
  final host = text.split('/').first.split(':').first.toLowerCase();
  return host == 'localhost' || host.endsWith('.local') || RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);
}

/// The boxes this phone knows, loaded from [pairingStoreProvider]; pairing adds one and links to it.
class KnownBoxesNotifier extends AsyncNotifier<KnownBoxes> {
  @override
  Future<KnownBoxes> build() async {
    final raw = await ref.read(pairingStoreProvider).read();
    if (raw == null) return KnownBoxes.none;
    final Map<String, Object?> json;
    final List<Object?> records;
    try {
      json = jsonDecode(raw) as Map<String, Object?>;
      records = json['boxes']! as List<Object?>;
    } on Object {
      return KnownBoxes.none; // unreadable (another version's): pair again rather than fail to start
    }
    // One damaged record costs that box only: the others load, and the next save keeps them.
    final boxes = <KnownBox>[];
    for (final record in records) {
      try {
        boxes.add(KnownBox.fromJson(record! as Map<String, Object?>));
      } on Object {
        continue;
      }
    }
    final current = json['current'];
    return KnownBoxes(boxes, currentId: current is String ? current : null);
  }

  /// Pairs with the box at [base], keeps it and links to it. A box behind Cloudflare Access (plan D-m) is signed in to
  /// first, in the browser, with the Studio's login; no code anywhere (m-v1 1.8). The refresh token is kept. Throws the
  /// client's errors, and [AccessSignInNeeded] when the sign-in did not finish.
  Future<KnownBox> pair(Uri base, {required String deviceName}) async {
    deviceName = shownDeviceName(deviceName);
    final pair = ref.read(pairFunctionProvider);
    Future<Pairing> attempt([HeadersProvider? gate]) =>
        pair(base, deviceName: deviceName, platform: contractPlatform(), gate: gate);
    Pairing pairing;
    AccessClient? access;
    String? refresh;
    try {
      pairing = await attempt();
    } on AccessRequired catch (required) {
      access = await AccessClient.discover(required, redirectUri: accessRedirect, resource: base.toString());
      final gate = AccessGate(access, onRefreshToken: (t) => refresh = t);
      try {
        await gate.signIn(ref.read(browserLoginProvider));
        pairing = await attempt(gate.headers);
      } finally {
        gate.close();
      }
    }
    final box = KnownBox.of(pairing, pairedAt: DateTime.now().toUtc(), access: access, deviceName: deviceName);
    final store = ref.read(pairingStoreProvider);
    if (access != null) await store.writeKey(accessRefreshKey(box.boxId), refresh);
    final now = await future;
    await _save(KnownBoxes([box, ...now.boxes.where((b) => b.boxId != box.boxId)], currentId: box.boxId));
    return box;
  }

  /// The box is behind Access now (it was not when it was paired, or its client changed): keeps its client.
  Future<void> setAccess(String boxId, AccessClient client) async {
    final now = await future;
    await _save(
      KnownBoxes([for (final b in now.boxes) b.boxId == boxId ? b.withAccess(client) : b], currentId: now.currentId),
    );
  }

  /// Keeps a box's rotated Access refresh token (null forgets it).
  Future<void> keepAccessRefresh(String boxId, String? token) =>
      ref.read(pairingStoreProvider).writeKey(accessRefreshKey(boxId), token);

  /// Reads a box's kept Access refresh token.
  Future<String?> accessRefresh(String boxId) => ref.read(pairingStoreProvider).readKey(accessRefreshKey(boxId));

  /// Links to another known box.
  Future<void> select(String boxId) async {
    final now = await future;
    await _save(KnownBoxes(now.boxes, currentId: boxId));
  }

  /// The box unpaired this phone: it stays in the list, marked, and the app is linked to nothing.
  Future<void> markRevoked(String boxId) async {
    final now = await future;
    await _save(
      KnownBoxes([
        for (final b in now.boxes) b.boxId == boxId ? b.asRevoked() : b,
      ], currentId: now.currentId == boxId ? null : now.currentId),
    );
  }

  /// Forgets a box here, as if it had never been paired: its record, its key, what the phone kept of it offline
  /// (`swarmbox.cache.<box>.*`) and its Access session (signed out, the refresh token revoked) go, and the app is
  /// linked to nothing if it was the current one (back to Connect). The box keeps the device listed until it is removed
  /// there (`swarmbox mobile devices`).
  Future<void> forget(String boxId) async {
    final now = await future;
    final store = ref.read(pairingStoreProvider);
    final refresh = await store.readKey(accessRefreshKey(boxId));
    await store.writeKey(accessRefreshKey(boxId), null);
    final cache = ref.read(localCacheStoreProvider);
    for (final key in boxCacheKeys(boxId)) {
      await cache.delete(key);
    }
    await _save(
      KnownBoxes([
        for (final b in now.boxes)
          if (b.boxId != boxId) b,
      ], currentId: now.currentId == boxId ? null : now.currentId),
    );
    final access = now.boxes.where((b) => b.boxId == boxId).firstOrNull?.access;
    if (access != null && refresh != null) {
      final gate = AccessGate(access, refreshToken: refresh);
      try {
        await gate.signOut().timeout(const Duration(seconds: 10));
      } on Object {
        // Forgotten here anyway: Access ends the session at the grant's end.
      } finally {
        gate.close();
      }
    }
  }

  Future<void> _save(KnownBoxes next) async {
    await ref
        .read(pairingStoreProvider)
        .write(jsonEncode({'current': next.currentId, 'boxes': next.boxes.map((b) => b.toJson()).toList()}));
    state = AsyncData(next);
  }
}

final knownBoxesProvider = AsyncNotifierProvider<KnownBoxesNotifier, KnownBoxes>(KnownBoxesNotifier.new);
