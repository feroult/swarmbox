import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// The device's ECDSA P-256 key (contracts/README.md, "Pairing and signing"): its public key as SubjectPublicKeyInfo DER,
/// its signatures over SHA-256 as IEEE P1363 (r ‖ s, 64 bytes), both base64url without padding, as the box's WebCrypto
/// reads them. Signing is deterministic (RFC 6979). Pure Dart, so it runs on every platform, the web included.
///
/// This key lives in software (its private scalar is kept by the app in the platform's secure storage); the design's
/// hardware-bound key (Secure Enclave, StrongBox) comes with a platform package later (09-skeleton).
final class DeviceKey {
  DeviceKey._(this._private, this._public);

  /// A new key, from the platform's secure random source.
  factory DeviceKey.generate({Random? random}) {
    final seed = random ?? Random.secure();
    final fortuna = FortunaRandom()
      ..seed(KeyParameter(Uint8List.fromList(List<int>.generate(32, (_) => seed.nextInt(256)))));
    final generator = ECKeyGenerator()..init(ParametersWithRandom(ECKeyGeneratorParameters(_curve), fortuna));
    final pair = generator.generateKeyPair();
    return DeviceKey._(pair.privateKey, pair.publicKey);
  }

  /// The key whose private scalar is [privateHex] (what [privateHex] gave).
  factory DeviceKey.fromPrivateHex(String privateHex) {
    final d = BigInt.parse(privateHex, radix: 16);
    if (d <= BigInt.zero || d >= _curve.n) throw const FormatException('not a P-256 private key');
    final q = (_curve.G * d)!;
    return DeviceKey._(ECPrivateKey(d, _curve), ECPublicKey(q, _curve));
  }

  static final _curve = ECCurve_secp256r1();

  final ECPrivateKey _private;
  final ECPublicKey _public;

  /// The private scalar, hex: what the app stores to keep this key.
  String get privateHex => _private.d!.toRadixString(16).padLeft(64, '0');

  /// The public key, SubjectPublicKeyInfo DER, base64url without padding (91 bytes).
  String get publicKeySpki => _b64u(Uint8List.fromList([..._spkiPrefix, ..._public.Q!.getEncoded(false)]));

  /// [message]'s UTF-8 bytes signed: ECDSA P-256 / SHA-256, P1363, base64url.
  String sign(String message) {
    final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))
      ..init(true, PrivateKeyParameter<ECPrivateKey>(_private));
    final sig = signer.generateSignature(Uint8List.fromList(utf8.encode(message))) as ECSignature;
    return _b64u(Uint8List.fromList([..._fixed(sig.r), ..._fixed(sig.s)]));
  }
}

/// Whether [signature] (P1363, base64url) is [message] signed by [publicKeySpki] (SPKI DER, base64url): what the box checks.
bool verifyDeviceSignature(String publicKeySpki, String message, String signature) {
  final Uint8List spki;
  final Uint8List sig;
  try {
    spki = _unb64u(publicKeySpki);
    sig = _unb64u(signature);
  } on FormatException {
    return false;
  }
  if (spki.length != 91 || sig.length != 64) return false;
  for (var i = 0; i < _spkiPrefix.length; i++) {
    if (spki[i] != _spkiPrefix[i]) return false;
  }
  final curve = ECCurve_secp256r1();
  final ECPoint? q;
  try {
    q = curve.curve.decodePoint(spki.sublist(_spkiPrefix.length));
  } on Object {
    return false;
  }
  final verifier = ECDSASigner(SHA256Digest())..init(false, PublicKeyParameter<ECPublicKey>(ECPublicKey(q, curve)));
  final r = _big(sig.sublist(0, 32));
  final s = _big(sig.sublist(32));
  return verifier.verifySignature(Uint8List.fromList(utf8.encode(message)), ECSignature(r, s));
}

/// The DER of SubjectPublicKeyInfo { id-ecPublicKey, prime256v1 } up to the point: a P-256 public key is this and its 65
/// bytes (04 ‖ X ‖ Y).
const _spkiPrefix = [
  0x30,
  0x59,
  0x30,
  0x13,
  0x06,
  0x07,
  0x2a,
  0x86,
  0x48,
  0xce,
  0x3d,
  0x02,
  0x01,
  0x06,
  0x08,
  0x2a,
  0x86,
  0x48,
  0xce,
  0x3d, //
  0x03, 0x01, 0x07, 0x03, 0x42, 0x00,
];

Uint8List _fixed(BigInt v) {
  final out = Uint8List(32);
  var x = v;
  for (var i = 31; i >= 0; i--) {
    out[i] = (x & BigInt.from(0xff)).toInt();
    x = x >> 8;
  }
  return out;
}

BigInt _big(List<int> bytes) => bytes.fold(BigInt.zero, (acc, b) => (acc << 8) | BigInt.from(b));

String _b64u(Uint8List bytes) => base64Url.encode(bytes).replaceAll('=', '');

Uint8List _unb64u(String s) => base64Url.decode(s.padRight(s.length + (4 - s.length % 4) % 4, '='));
