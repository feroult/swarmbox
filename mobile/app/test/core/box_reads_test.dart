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

/// m-v1 1.9 (04 §4.7) through the app's links: typed reads, gated by `meta`'s capabilities, the box's refusals as
/// [LinkRefusal]s.
void main() {
  group('the paired link, against the fake box', () {
    late FakeBoxServer server;
    late Pairing pairing;
    late DateTime now;

    // flutter test answers every HTTP call 400 by default; these talk to a real server on 127.0.0.1.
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

    test('every read comes back typed from the box', () async {
      final link = await live();
      expect((await link.fileStat('README.md', cwd: '~/shop-api')).category, FileCategory.markdown);
      expect((await link.fileList('~/shop-api/src')).entries.map((e) => e.name), containsAll(['auth', 'payments']));
      expect((await link.fileRead('~/shop-api/data/orders.csv')).text, startsWith('order_id,'));
      expect((await link.fileRaw('~/shop-api/docs/img/backoff.png')).mime, 'image/png');
      expect((await link.previews()).previews, hasLength(3));
      expect((await link.usage(period: UsagePeriod.month)).period, UsagePeriod.month);
      expect((await link.worktreeDetail('wt_retry-jitter')).commits, hasLength(2));
      expect((await link.worktreeDiff('wt_retry-jitter')).text, contains('+++ b/src/payments/retry.py'));
    });

    test('the box\'s refusals come with its code', () async {
      final link = await live();
      await expectLater(link.fileStat('/etc/passwd'), _refused('outside_root'));
      await expectLater(link.removeWorktree('wt_retry-jitter'), _refused('unmerged_commits'));
    });

    test('a push is followed through the detail until it is pushed', () async {
      final link = await live();
      final started = await link.pushWorktree('wt_retry-jitter');
      final states = await link
          .followPush('wt_retry-jitter', every: const Duration(milliseconds: 10))
          .map((job) {
            now = now.add(const Duration(seconds: 1)); // the box's clock moves on between two polls
            return job.state;
          })
          .toList()
          .timeout(const Duration(seconds: 5));
      expect(states.first, PushState.pushing);
      expect(states.last, PushState.pushed);
      expect(started.job.jobId, isNotEmpty);
    });

    test('sync and a forced remove reach the box', () async {
      final link = await live();
      expect((await link.syncWorktree('wt_backoff-cap', rebase: true)).conflict, isTrue);
      expect(server.commands.last.json, {'rebase': true});
      await link.removeWorktree('wt_retry-jitter', force: true);
      expect(server.commands.last.json, {'confirm': true, 'force': true});
      expect(server.box.snapshot.worktrees, isEmpty);
    });

    test('a box without a capability is not asked: the call is refused unsupported', () async {
      server.metaPatch['capabilities'] = ['sysop', 'worktrees'];
      final link = await live();
      await expectLater(link.fileList('~'), _refused('unsupported'));
      await expectLater(link.usage(), _refused('unsupported'));
      await expectLater(link.pushWorktree('wt_retry-jitter'), _refused('unsupported'));
      expect(server.readRequests, isEmpty);
      expect(server.commands, isEmpty);
    });
  });

  group('the demo link', () {
    test('serves every read from the demo box, its refusals as every link reports them', () async {
      final link = DemoLink();
      addTearDown(link.close);
      expect(link.capabilities, containsAll(FakeBox.readsOf19));
      expect((await link.fileList('~')).entries.map((e) => e.name), containsAll(['shop-api', 'swarmbox']));
      expect((await link.fileRaw('/tmp/shots/checkout.png')).bytes, isNotEmpty);
      expect((await link.usage(period: UsagePeriod.week)).series, isNotEmpty);
      expect((await link.previews()).previews.map((p) => p.state), contains(PreviewState.down));
      expect((await link.worktreeDetail('wt_wt-0340')).ahead, 3);
      expect((await link.syncWorktree('wt_retry-jitter')).synced, isTrue);
      await expectLater(link.fileRead('~/shop-api/docs/img/backoff.png'), _refused('not_text'));
      await expectLater(link.pushWorktree('wt_wt-0340'), _refused('dirty_base'));
    });
  });
}
