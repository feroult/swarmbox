import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox/features/sysop_activity/data/activity_source.dart';
import 'package:swarmbox/features/sysop_activity/domain/sysop_activity.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

/// The sysop's activity of a paired box (m-v1 1.14): [BoxActivitySource] over the link's session, against the fake box,
/// which refuses a cancel or a delete without `confirm: true` as the box does.
void main() {
  late FakeBoxServer server;
  late Pairing pairing;

  setUpAll(() {
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
  });

  setUp(() async {
    final now = DateTime.now().toUtc();
    server = await FakeBoxServer.start(FakeBox.design(clock: () => now))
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

  test('reads the three lists, ends an automation and deletes a note, each with the confirm the box asks', () async {
    final source = BoxActivitySource(await live());
    final before = await source.read();
    expect(before.events, hasLength(3));
    expect(before.automations.map((a) => a.state), [AutomationState.active, AutomationState.paused]);
    expect(before.notes.map((n) => n.name), ['deploy-rules', 'shop-api', 'style']);

    await source.automation('a1', AutomationAction.pause);
    await source.automation('a2', AutomationAction.cancel);
    await source.deleteNote('style');
    expect(server.commands.last.signature, isNotNull);

    final after = await source.read();
    expect(after.automations.map((a) => a.state), [AutomationState.paused, AutomationState.ended]);
    expect(after.notes.map((n) => n.name), ['deploy-rules', 'shop-api']);
  });
}
