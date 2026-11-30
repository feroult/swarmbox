import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';

import 'device_key.dart';

/// The header that carries a command's signature (contracts/README.md, "Signed commands").
const signatureHeader = 'X-SB-Signature';

/// Signs the app's commands with the device key (contracts/README.md, "Signed commands"; sysop-first-design §11):
///
/// ```
/// X-SB-Signature: v1 ts=<unix s> key=<22 base64url> [step_up=1] sig=<P1363, base64url>
/// signed text:    METHOD\npath?query\nsha256hex(body)\nkey\nts\ndevice_id\nbox_id
/// ```
///
/// A new random [key] per command is what the box remembers for ten minutes to refuse a replay; [ts] must be within
/// 60 s of the box's clock, so [now] is the box's time as the app knows it (its clock with the skew the box's answers
/// showed), not the phone's alone.
final class CommandSigner {
  CommandSigner({
    required this.key,
    required this.deviceId,
    required this.boxId,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  final DeviceKey key;
  final String deviceId;
  final String boxId;
  final DateTime Function() _now;
  final Random _random;

  /// The value of [signatureHeader] for [method] on [pathAndQuery] (the path with its query, as sent) with [body] (the
  /// exact bytes sent; empty without a body). [stepUp]: the person passed the platform's biometric or PIN, or confirmed
  /// the exact action on the web.
  String sign({required String method, required String pathAndQuery, required List<int> body, bool stepUp = false}) {
    final ts = _now().millisecondsSinceEpoch ~/ 1000;
    final nonce = newKey(_random);
    final text = signedText(
      method: method,
      pathAndQuery: pathAndQuery,
      body: body,
      key: nonce,
      ts: ts,
      deviceId: deviceId,
      boxId: boxId,
    );
    return header(ts: ts, key: nonce, stepUp: stepUp, signature: key.sign(text));
  }

  /// The seven lines the signature covers, joined by `\n`.
  static String signedText({
    required String method,
    required String pathAndQuery,
    required List<int> body,
    required String key,
    required int ts,
    required String deviceId,
    required String boxId,
  }) => [method.toUpperCase(), pathAndQuery, sha256Hex(body), key, '$ts', deviceId, boxId].join('\n');

  /// The header's value.
  static String header({required int ts, required String key, required String signature, bool stepUp = false}) =>
      'v1 ts=$ts key=$key${stepUp ? ' step_up=1' : ''} sig=$signature';

  /// 16 random bytes, base64url without padding: 22 characters.
  static String newKey(Random random) =>
      base64Url.encode(Uint8List.fromList(List<int>.generate(16, (_) => random.nextInt(256)))).replaceAll('=', '');

  /// The SHA-256 of [bytes], lower-case hex.
  static String sha256Hex(List<int> bytes) {
    final digest = SHA256Digest().process(Uint8List.fromList(bytes));
    return [for (final b in digest) b.toRadixString(16).padLeft(2, '0')].join();
  }
}

/// A parsed [signatureHeader] (what a box, or the tests' fake box, reads): null when it is not the contract's shape.
final class CommandSignature {
  const CommandSignature({required this.ts, required this.key, required this.stepUp, required this.signature});

  static final _shape = RegExp(r'^v1 ts=(\d{1,12}) key=([A-Za-z0-9_-]{22})( step_up=1)? sig=([A-Za-z0-9_-]+)$');

  static CommandSignature? parse(String? header) {
    final m = header == null ? null : _shape.firstMatch(header);
    if (m == null) return null;
    return CommandSignature(
      ts: int.parse(m.group(1)!),
      key: m.group(2)!,
      stepUp: m.group(3) != null,
      signature: m.group(4)!,
    );
  }

  final int ts;
  final String key;
  final bool stepUp;
  final String signature;
}
