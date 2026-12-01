import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

void main() {
  late FakeBoxServer server;

  setUp(() async {
    server = await FakeBoxServer.start(FakeBox.design())
      ..auth = true
      ..codes.add('AAAAAAAAAAAAAAAAAAAAAA');
    addTearDown(server.close);
  });

  Future<Pairing> pair() =>
      pairDevice(server.base, code: 'AAAAAAAAAAAAAAAAAAAAAA', deviceName: 'Phone', platform: 'android');

  test('pairs once with the code: the box, the device and its key', () async {
    final pairing = await pair();
    expect(pairing.name, 'devbox');
    expect(pairing.boxId, server.box.meta.boxId);
    expect(server.devices[pairing.deviceId], pairing.key.publicKeySpki);
    await expectLater(pair(), throwsA(isA<BoxApiException>().having((e) => e.error.code, 'code', 'bad_code')));
  });

  test('without a code, a box not reached through its Access login asks for one', () async {
    await expectLater(
      pairDevice(server.base, deviceName: 'Phone', platform: 'android'),
      throwsA(isA<BoxApiException>().having((e) => e.error.code, 'code', 'code_needed')),
    );
    expect(server.devices, isEmpty);
  });

  test('logs in by signing the challenge, and reads the snapshot with the token', () async {
    final session = BoxSession(await pair());
    addTearDown(session.close);
    expect((await session.snapshot()).agents, isNotEmpty);
    expect(session.token, isNotNull);
    final auths = server.requestHeaders.map((h) => h.value('authorization')).whereType<String>();
    expect(auths, ['Bearer ${session.token}']);
  });

  test('an ended token means one more login, once, and the read succeeds', () async {
    final session = BoxSession(await pair());
    addTearDown(session.close);
    await session.snapshot();
    final first = session.token;
    server.expireTokens();
    expect((await session.snapshot()).agents, isNotEmpty);
    expect(session.token, isNot(first));
  });

  test('logins at the same time are one login', () async {
    final session = BoxSession(await pair());
    addTearDown(session.close);
    final before = server.requestHeaders.length;
    await Future.wait([session.login(), session.login(), session.login()]);
    expect(server.requestHeaders.length - before, 2, reason: 'one challenge, one token');
  });

  test('a key that is not the paired one is refused', () async {
    final pairing = await pair();
    final other = Pairing(
      base: pairing.base,
      boxId: pairing.boxId,
      deviceId: pairing.deviceId,
      key: DeviceKey.generate(),
      name: pairing.name,
    );
    final session = BoxSession(other);
    addTearDown(session.close);
    await expectLater(
      session.snapshot(),
      throwsA(isA<BoxApiException>().having((e) => e.error.code, 'code', 'bad_signature')),
    );
  });

  test('an unpaired device hears device_revoked, not a loop of logins', () async {
    final pairing = await pair();
    final session = BoxSession(pairing);
    addTearDown(session.close);
    await session.snapshot();
    server.devices.remove(pairing.deviceId);
    await expectLater(
      session.snapshot(),
      throwsA(isA<BoxApiException>().having((e) => e.error.code, 'code', 'device_revoked')),
    );
  });

  test('getBriefing reads GET /briefing with optional since', () async {
    final session = BoxSession(await pair());
    addTearDown(session.close);
    final full = await session.getBriefing();
    expect(full.headline, isNotEmpty);
    expect(full.needsYou, isNotEmpty);
    expect(full.sinceSeq, isNull);
    final since = Seq('e7', 10450);
    final scoped = await session.getBriefing(since: since);
    expect(scoped.sinceSeq, since);
    expect(scoped.worktreesReady, hasLength(1));
  });
}
