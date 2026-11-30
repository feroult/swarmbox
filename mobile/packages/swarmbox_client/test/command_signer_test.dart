import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:test/test.dart';

Map<String, Object?> _vector() =>
    jsonDecode(File('../../../contracts/m-v1/vectors/command-signature.json').readAsStringSync())
        as Map<String, Object?>;

void main() {
  final v = _vector();
  String text(String body) => CommandSigner.signedText(
    method: v['method']! as String,
    pathAndQuery: v['path']! as String,
    body: utf8.encode(body),
    key: v['key']! as String,
    ts: v['ts']! as int,
    deviceId: v['device_id']! as String,
    boxId: v['box_id']! as String,
  );

  test('the signed text of the contract\'s vector, exactly', () {
    expect(text(v['body']! as String), v['signed_text']);
  });

  test('the vector\'s signature verifies over that text, and not over the changed body', () {
    final key = v['public_key']! as String;
    final sig = v['signature']! as String;
    expect(verifyDeviceSignature(key, text(v['body']! as String), sig), isTrue);
    expect(verifyDeviceSignature(key, text(v['refused_body']! as String), sig), isFalse);
  });

  test('the header is the vector\'s, and reads back', () {
    final header = CommandSigner.header(
      ts: v['ts']! as int,
      key: v['key']! as String,
      signature: v['signature']! as String,
    );
    expect(header, v['header']);
    final parsed = CommandSignature.parse(header)!;
    expect((parsed.ts, parsed.key, parsed.stepUp, parsed.signature), (v['ts'], v['key'], false, v['signature']));
  });

  test('a command signed by a device: a fresh key each time, the box\'s time, step_up when asked', () {
    final device = DeviceKey.generate();
    final signer = CommandSigner(
      key: device,
      deviceId: 'd_1',
      boxId: 'bx_1',
      now: () => DateTime.utc(2026, 11, 30, 9, 43, 54),
      random: Random(7),
    );
    final body = utf8.encode('{"decision":"allow"}');
    final a = CommandSignature.parse(
      signer.sign(method: 'POST', pathAndQuery: '/m/v1/approvals/ap_9', body: body, stepUp: true),
    )!;
    final b = CommandSignature.parse(signer.sign(method: 'POST', pathAndQuery: '/m/v1/approvals/ap_9', body: body))!;
    expect(a.ts, DateTime.utc(2026, 11, 30, 9, 43, 54).millisecondsSinceEpoch ~/ 1000);
    expect((a.stepUp, b.stepUp), (true, false));
    expect(a.key, isNot(b.key));
    expect(a.key, hasLength(22));
    final signed = CommandSigner.signedText(
      method: 'POST',
      pathAndQuery: '/m/v1/approvals/ap_9',
      body: body,
      key: a.key,
      ts: a.ts,
      deviceId: 'd_1',
      boxId: 'bx_1',
    );
    expect(verifyDeviceSignature(device.publicKeySpki, signed, a.signature), isTrue);
  });

  test('the hash of no body is the empty string\'s', () {
    expect(CommandSigner.sha256Hex(const []), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  });

  test('a header that is not the contract\'s shape is not read', () {
    expect(CommandSignature.parse(null), isNull);
    expect(CommandSignature.parse('v2 ts=1 key=Hk3v9QzT0pL2mN8rB5xYwA sig=abc'), isNull);
    expect(CommandSignature.parse('v1 ts=1 key=short sig=abc'), isNull);
  });
}
