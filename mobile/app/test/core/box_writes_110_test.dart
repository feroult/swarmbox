import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

Matcher _refused(String code) => throwsA(isA<LinkRefusal>().having((r) => r.code, 'code', code));

/// m-v1 1.10 (04 §4.8) through the app's links: typed writes, gated by `meta`'s capabilities, refusals as
/// [LinkRefusal]s.
void main() {
  group('the paired link, against the fake box', () {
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

    test('every 1.10 write reaches the box and returns its typed result', () async {
      final link = await live();
      const repo = 'f_3a9c1e07b2d4f611';

      expect((await link.sharePreview(8000)).port, 8000);
      await expectLater(link.removePreview(5173), _refused('confirm_required'));
      expect((await link.removePreview(5173, confirm: true)).removed, [5173]);
      expect((await link.prunePreviews()).removed, [8080]);

      await link.closeAgent('t3', park: true);
      await link.renameParked('p_8d21f4', 'Polish');
      await link.forgetParked('p_8d21f4');

      expect((await link.commitWorktree('wt_auth-retry', thenMerge: true)).queued, isTrue);
      expect((await link.cancelQueuedMerge('wt_auth-retry')).queued, isFalse);
      expect((await link.resolveWorktree('wt_backoff-cap')).agentId, 't2');

      expect((await link.repoMainAction(repo, RepoMainAction.push))?.state, PushState.pushing);
      final all = await link.mergeAllWorktrees(repo);
      expect((all.merged.length, all.queued.length, all.refused.length), (1, 1, 1));
    });

    test('a box without 1.10 capabilities is not asked: refused unsupported', () async {
      server.metaPatch['capabilities'] = ['sysop', 'worktrees', ...FakeBox.readsOf19];
      final link = await live();
      const repo = 'f_3a9c1e07b2d4f611';

      await expectLater(link.sharePreview(8000), _refused('unsupported'));
      await expectLater(link.closeAgent('t3', park: true), _refused('unsupported'));
      await expectLater(link.renameParked('p_8d21f4', 'x'), _refused('unsupported'));
      await expectLater(link.commitWorktree('wt_auth-retry'), _refused('unsupported'));
      await expectLater(link.repoMainAction(repo, RepoMainAction.push), _refused('unsupported'));
      await expectLater(link.mergeAllWorktrees(repo), _refused('unsupported'));
      expect(server.commands, isEmpty);
    });
  });

  group('the demo link', () {
    test('serves every 1.10 write from the demo box', () async {
      final link = DemoLink();
      addTearDown(link.close);
      const repo = 'f_3a9c1e07b2d4f611';

      expect(link.capabilities, containsAll(FakeBox.writesOf110));
      expect((await link.sharePreview(8000)).urls.public, isNotEmpty);
      expect((await link.prunePreviews()).removed, [8080]);
      await link.closeAgent('t3', park: true);
      await link.renameParked('p_8d21f4', 'Mobile');
      await link.forgetParked('p_8d21f4');
      expect((await link.resolveWorktree('wt_backoff-cap')).agentId, 't2');
      expect((await link.repoMainAction(repo, RepoMainAction.push))?.state, PushState.pushing);
      final all = await link.mergeAllWorktrees(repo);
      expect((all.merged.length, all.queued.length, all.refused.length), (1, 1, 1));
    });
  });
}
