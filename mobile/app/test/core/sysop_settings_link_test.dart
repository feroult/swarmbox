import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

/// The sysop's settings of 1.14 through a paired link, against the fake box: sent as `PATCH /sysop/config`, and the
/// link's meta says them once the box took them (the box sends no event for them).
void main() {
  late FakeBoxServer server;
  late Pairing pairing;

  setUpAll(() {
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
  });

  setUp(() async {
    server = await FakeBoxServer.start(FakeBox.design())
      ..auth = true;
    addTearDown(server.close);
    pairing = await pairDevice(server.base, deviceName: 'Phone', platform: 'android');
  });

  Future<PairedLink> live() async {
    final link = PairedLink(pairing, firstRetry: const Duration(milliseconds: 50));
    addTearDown(link.close);
    if (link.status.health != LinkHealth.live) {
      await link.statusChanges.firstWhere((s) => s.health == LinkHealth.live).timeout(const Duration(seconds: 5));
    }
    return link;
  }

  test('a change is taken by the box and the link\'s meta says it', () async {
    final link = await live();
    expect(link.meta.sysop?.brain, 'claude');
    await link.updateSysopSettings(const UpdateSysopConfigRequest(brain: 'codex', countdown: 8, autoname: false));
    expect(server.box.meta.sysop?.brain, 'codex');
    expect((link.meta.sysop?.brain, link.meta.sysop?.countdown, link.meta.sysop?.autoname), ('codex', 8, false));
    expect(link.meta.sysop?.model, 'claude-sonnet-4-6');
  });

  test('a brain the box does not offer is refused and the meta stays', () async {
    final link = await live();
    await expectLater(
      link.updateSysopSettings(const UpdateSysopConfigRequest(brain: 'nobody')),
      throwsA(isA<LinkRefusal>().having((r) => r.code, 'code', 'bad_body')),
    );
    expect(link.meta.sysop?.brain, 'claude');
  });
}
