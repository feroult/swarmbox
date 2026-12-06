import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox/features/admin/application/admin_provider.dart';
import 'package:swarmbox/features/admin/data/box_admin_source.dart';
import 'package:swarmbox/features/admin/domain/admin.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

Matcher _refused(String code) => throwsA(isA<LinkRefusal>().having((r) => r.code, 'code', code));

/// The administration of a paired box (m-v1 1.14): [BoxAdminSource] over the link's session, against the fake box, and
/// the provider that chooses it when `meta` has `box.admin`.
void main() {
  late FakeBoxServer server;
  late Pairing pairing;
  late DateTime now;

  setUpAll(() {
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
  });

  setUp(() async {
    now = DateTime.now().toUtc();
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

  test('a stack waiting for trust: the trust is a job of phases, followed until the project is ready', () async {
    final source = BoxAdminSource(await live());
    final waiting = (await source.stacks()).projects.where((p) => p.waitsForTrust).single;
    final job = await source.stackProject(waiting.path, StackAction.trust);
    expect(
      (job.kind, job.state, job.target, job.cancellable),
      (AdminJobKind.stackTrust, AdminJobState.running, waiting.path, true),
    );
    expect(job.phases.first.state, AdminPhaseState.running);
    expect(server.commands.last.signature?.stepUp, isTrue);
    now = now.add(server.box.adminStep * 4);
    final done = await source.job(job.id);
    expect((done.state, done.fraction), (AdminJobState.ok, 1.0));
    expect((await source.stacks()).projects.firstWhere((p) => p.path == waiting.path).waitsForTrust, isFalse);
  });

  test('packages, addons and models read as the screens show them; each write is its kind of job', () async {
    final source = BoxAdminSource(await live());
    expect((await source.packages()).installed.map((p) => p.name), ['gh', 'jq', 'ripgrep']);
    expect((await source.searchPackages('sql')).map((p) => (p.name, p.installed)), [
      ('postgresql_17', false),
      ('sqlite', false),
    ]);
    expect((await source.package('sqlite', add: true)).kind, AdminJobKind.packageAdd);
    now = now.add(server.box.adminStep * 3);
    expect((await source.addons()).firstWhere((a) => a.name == 'voice').restartsService, isTrue);
    expect((await source.addon('opencode', enable: true)).kind, AdminJobKind.addonEnable);
    final models = await source.models();
    expect((models.loaded?.id, models.gpu, models.models.length), ('qwen3-8b', true, 2));
    expect((await source.searchModels('qwen3')).map((h) => h.fits), [true, true, false]);
    final quick = await source.model('qwen3-4b', ModelAction.makeDefault);
    expect((quick.kind, quick.state), (AdminJobKind.modelDefault, AdminJobState.ok));
  });

  test('refusals come as the box says them; an unconfirmed destructive write is never sent', () async {
    final source = BoxAdminSource(await live());
    final add = await source.package('htop', add: true);
    await expectLater(source.stackGc(confirm: true), _refused('job_busy'));
    expect((await source.cancelJob(add.id)).state, AdminJobState.cancelled);
    final sent = server.commands.length;
    await expectLater(source.stackGc(confirm: false), _refused('confirm_required'));
    await expectLater(source.model('qwen3-4b', ModelAction.remove), _refused('confirm_required'));
    expect(server.commands, hasLength(sent));
    await expectLater(source.model('qwen3-8b', ModelAction.remove, confirm: true), _refused('model_in_use'));
  });

  test('a paired box with box.admin gets the real source; one of 1.14 without it says it was not allowed', () async {
    final link = await live();
    final container = ProviderContainer(overrides: [boxLinkProvider.overrideWithValue(link)]);
    addTearDown(container.dispose);
    container.listen(boxLinkStatusProvider, (_, _) {});
    await container.read(boxLinkStatusProvider.future);
    expect(container.read(adminSourceProvider), isA<BoxAdminSource>());
    expect(container.read(adminAccessProvider), AdminAccess.allowed);

    server.metaPatch['capabilities'] = [...server.box.meta.capabilities.where((c) => c != 'box.admin')];
    final without = await live();
    final other = ProviderContainer(overrides: [boxLinkProvider.overrideWithValue(without)]);
    addTearDown(other.dispose);
    other.listen(boxLinkStatusProvider, (_, _) {});
    await other.read(boxLinkStatusProvider.future);
    expect(other.read(adminSourceProvider), isNull);
    expect(other.read(adminAccessProvider), AdminAccess.notAllowed);
  });
}
