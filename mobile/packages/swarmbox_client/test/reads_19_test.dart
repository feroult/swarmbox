import 'dart:io';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

/// m-v1 1.9 (04 §4.7) through a paired session: the reads, and the worktree commands push, sync and remove.
void main() {
  late FakeBoxServer server;
  late BoxSession session;
  var now = DateTime.utc(2026, 11, 30, 9, 43, 54);

  setUp(() async {
    now = DateTime.utc(2026, 11, 30, 9, 43, 54);
    server = await FakeBoxServer.start(FakeBox.design(clock: () => now))
      ..auth = true;
    addTearDown(server.close);
    session = BoxSession(await pairDevice(server.base, deviceName: 'Phone', platform: 'ios'));
    addTearDown(session.close);
  });

  Matcher refused(int status, String code) =>
      throwsA(isA<BoxApiException>().having((e) => (e.status, e.error.code), 'status and code', (status, code)));

  test('every read, logged in, asks what it was given and reads what the contract allows', () async {
    final reads = <(String, Map<String, Object?>)>[
      ('file-stat', (await session.fileStat('payments/retry.py:12', cwd: '~/shop-api/src')).toJson()),
      ('file-list', (await session.fileList('~/shop-api')).toJson()),
      ('file-text', (await session.fileRead('~/shop-api/README.md', max: 64)).toJson()),
      ('preview-list', (await session.previews()).toJson()),
      ('usage-report', (await session.usage(period: UsagePeriod.day)).toJson()),
      ('worktree-detail', (await session.worktree('wt_retry-jitter')).toJson()),
      ('diff', (await session.worktreeDiff('wt_retry-jitter', file: 'tests/test_retry.py')).toJson()),
    ];
    for (final (schema, json) in reads) {
      expect(contractErrors(schema, json), isEmpty, reason: schema);
    }
    expect(
      [for (final u in server.readRequests) u.toString()],
      [
        '/m/v1/files/stat?path=payments%2Fretry.py%3A12&cwd=~%2Fshop-api%2Fsrc',
        '/m/v1/files/list?path=~%2Fshop-api',
        '/m/v1/files/read?path=~%2Fshop-api%2FREADME.md&max=64',
        '/m/v1/previews',
        '/m/v1/usage?period=24h',
        '/m/v1/worktrees/wt_retry-jitter',
        '/m/v1/worktrees/wt_retry-jitter/diff?file=tests%2Ftest_retry.py',
      ],
    );
    expect(reads.first.$2['line'], 12);
  });

  test('raw gives the file\'s bytes and the box\'s type', () async {
    final png = await session.fileRaw('~/shop-api/docs/img/backoff.png');
    expect(png.mime, 'image/png');
    expect(png.bytes.sublist(1, 4), 'PNG'.codeUnits);
  });

  test('raw bytes without the box\'s sandbox header are not trusted', () async {
    final front = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => front.close(force: true));
    front.listen((r) async {
      r.response
        ..headers.contentType = ContentType.html
        ..write('<html><body>Sign in</body></html>');
      await r.response.close();
    });
    final api = BoxApi(Uri.parse('http://127.0.0.1:${front.port}/m/v1'));
    addTearDown(api.close);
    await expectLater(api.fileRaw('~/x.html'), throwsA(isA<BoxProtocolError>()));
  });

  test('the box\'s file refusals come with its status and code', () async {
    await expectLater(session.fileStat('/etc/passwd'), refused(403, 'outside_root'));
    await expectLater(session.fileRead('~/.ssh/id_ed25519'), refused(403, 'restricted_path'));
    await expectLater(session.fileList('~/nope'), refused(404, 'not_found'));
    await expectLater(session.fileRead('~/shop-api/docs/img/backoff.png'), refused(422, 'not_text'));
    await expectLater(session.fileRaw('~/shop-api/src'), refused(400, 'not_a_file'));
  });

  test('a usage period travels as the box names it', () {
    expect([for (final p in UsagePeriod.values.take(4)) usagePeriodWire(p)], ['24h', '7d', '30d', 'all']);
    expect(() => usagePeriodWire(UsagePeriod.unknown), throwsArgumentError);
  });

  test('push is signed, and polling the detail follows it until it is pushed', () async {
    final started = await session.pushWorktree('wt_retry-jitter');
    final c = server.commands.single;
    expect((c.path, c.refused), ('/m/v1/worktrees/wt_retry-jitter/push', null));
    expect(c.json, isEmpty);
    expect(started.job.state, PushState.pushing);
    await expectLater(session.pushWorktree('wt_retry-jitter'), refused(409, 'push_running'));
    now = now.add(const Duration(seconds: 5));
    final after = await session.worktree('wt_retry-jitter');
    expect(
      (after.main.push!.jobId, after.main.push!.state, after.main.ahead),
      (started.job.jobId, PushState.pushed, 0),
    );
  });

  test('sync sends rebase only when asked, and a conflict is a result', () async {
    final conflict = await session.syncWorktree('wt_backoff-cap', rebase: true);
    expect(server.commands.last.json, {'rebase': true});
    expect((conflict.ok, conflict.conflict, conflict.mode), (false, true, SyncMode.rebase));
    final synced = await session.syncWorktree('wt_retry-jitter');
    expect(server.commands.last.json, <String, Object?>{});
    expect((synced.ok, synced.synced, synced.behind), (true, true, 0));
  });

  test('remove always says confirm; unmerged work is refused unless forced', () async {
    await expectLater(session.removeWorktree('wt_retry-jitter'), refused(409, 'unmerged_commits'));
    expect(server.commands.last.json, {'confirm': true});
    final ack = await session.removeWorktree('wt_retry-jitter', force: true);
    expect(server.commands.last.json, {'confirm': true, 'force': true});
    expect(ack.ok, isTrue);
    expect(server.box.snapshot.worktrees, isEmpty);
  });
}
