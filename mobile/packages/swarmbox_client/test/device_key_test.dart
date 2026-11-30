import 'dart:convert';
import 'dart:io';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:test/test.dart';

Map<String, Object?> _vector() =>
    jsonDecode(File('../../../contracts/m-v1/vectors/auth-signature.json').readAsStringSync()) as Map<String, Object?>;

void main() {
  test('the contract\'s vector verifies, and its changed message does not', () {
    final v = _vector();
    expect(
      verifyDeviceSignature(v['public_key']! as String, v['message']! as String, v['signature']! as String),
      isTrue,
    );
    expect(
      verifyDeviceSignature(v['public_key']! as String, v['refused_message']! as String, v['signature']! as String),
      isFalse,
    );
  });

  test('a new key signs what it verifies, and not another message', () {
    final key = DeviceKey.generate();
    final sig = key.sign('n0nce.d_1a2b3c4d.bx_7f3a9c');
    expect(verifyDeviceSignature(key.publicKeySpki, 'n0nce.d_1a2b3c4d.bx_7f3a9c', sig), isTrue);
    expect(verifyDeviceSignature(key.publicKeySpki, 'n0nce.d_1a2b3c4d.bx_other', sig), isFalse);
    expect(verifyDeviceSignature(DeviceKey.generate().publicKeySpki, 'n0nce.d_1a2b3c4d.bx_7f3a9c', sig), isFalse);
  });

  test('its public key and signatures have the contract\'s shapes', () {
    final key = DeviceKey.generate();
    expect(key.publicKeySpki, matches(RegExp(r'^[A-Za-z0-9_-]{120,124}$')));
    expect(key.sign('x'), matches(RegExp(r'^[A-Za-z0-9_-]{86}$')));
  });

  test('kept as its private scalar, it is the same key', () {
    final key = DeviceKey.generate();
    final again = DeviceKey.fromPrivateHex(key.privateHex);
    expect(again.publicKeySpki, key.publicKeySpki);
    expect(verifyDeviceSignature(key.publicKeySpki, 'm', again.sign('m')), isTrue);
  });

  test('what is not a key or a signature does not verify', () {
    final key = DeviceKey.generate();
    expect(verifyDeviceSignature('MCowBQYDK2VwAyEA', 'm', key.sign('m')), isFalse);
    expect(verifyDeviceSignature(key.publicKeySpki, 'm', 'not base64!'), isFalse);
    expect(() => DeviceKey.fromPrivateHex('0'), throwsFormatException);
  });

  test('the box\'s WebCrypto verifies what this key signs', () async {
    final key = DeviceKey.generate();
    const message = 'Zq3Tn0m3rY4b8sJxW2pQ1A.d_7c1f09a2.bx_7f3a9c';
    final script =
        '''
const { subtle } = globalThis.crypto;
const k = await subtle.importKey('spki', Buffer.from('${key.publicKeySpki}', 'base64url'), { name: 'ECDSA', namedCurve: 'P-256' }, false, ['verify']);
const ok = await subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, k, Buffer.from('${key.sign(message)}', 'base64url'), new TextEncoder().encode('$message'));
console.log(ok ? 'VERIFIED' : 'REFUSED');
''';
    final r = await Process.run('node', ['--input-type=module', '-e', script]);
    expect(r.stdout.toString().trim(), 'VERIFIED', reason: r.stderr.toString());
  }, skip: Process.runSync('which', ['node']).exitCode == 0 ? false : 'needs node');
}
