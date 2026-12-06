import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

/// m-v1 1.12 (04 §4.9) through a paired session: the box settings read and their signed PATCH, schema-checked.
void main() {
  late FakeBoxServer server;
  late BoxSession session;

  setUp(() async {
    final now = DateTime.utc(2026, 11, 30, 9, 43, 54);
    server = await FakeBoxServer.start(FakeBox.design(clock: () => now))
      ..auth = true;
    addTearDown(server.close);
    session = BoxSession(await pairDevice(server.base, deviceName: 'Phone', platform: 'ios'));
    addTearDown(session.close);
  });

  test('the settings read and a signed change match the 1.12 schemas', () async {
    final read = await session.boxSettings();
    expect(contractErrors('box-settings', read.toJson()), isEmpty);

    const change = UpdateBoxSettingsRequest(worktreeMode: WorktreeMode.sameFolder);
    expect(contractErrors('box-settings-request', change.toJson()), isEmpty);
    final after = await session.updateBoxSettings(change);
    expect(after.worktreeMode, WorktreeMode.sameFolder);
    expect(contractErrors('box-settings', after.toJson()), isEmpty);
    expect((server.commands.last.method, server.commands.last.path), ('PATCH', '/m/v1/box/settings'));
  });

  test('an agent the box has not installed is refused with its code', () async {
    await expectLater(
      session.updateBoxSettings(const UpdateBoxSettingsRequest(defaultAgent: 'gemini')),
      throwsA(isA<BoxApiException>().having((e) => e.error.code, 'code', 'unknown_agent')),
    );
  });
}
