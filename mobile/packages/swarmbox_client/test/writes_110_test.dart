import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

/// m-v1 1.10 (04 §4.8) through a paired session: preview writes, park and parked writes, worktree commit/resolve/cancel
/// and repo main/merge-all, signed and schema-checked, plus `FakeBoxServer`'s confirm refusals.
void main() {
  late FakeBoxServer server;
  late BoxSession session;
  late Pairing pairing;
  var now = DateTime.utc(2026, 11, 30, 9, 43, 54);

  setUp(() async {
    now = DateTime.utc(2026, 11, 30, 9, 43, 54);
    server = await FakeBoxServer.start(FakeBox.design(clock: () => now))
      ..auth = true;
    addTearDown(server.close);
    pairing = await pairDevice(server.base, deviceName: 'Phone', platform: 'ios');
    session = BoxSession(pairing);
    addTearDown(session.close);
  });

  Matcher refused(int status, String code) =>
      throwsA(isA<BoxApiException>().having((e) => (e.status, e.error.code), 'status and code', (status, code)));

  Future<CommandAck> rawCommand(String method, String path, Map<String, Object?>? body) async {
    await session.login();
    final signer = CommandSigner(
      key: pairing.key,
      deviceId: pairing.deviceId,
      boxId: pairing.boxId,
      now: session.api.time.now,
    );
    final authed = BoxApi(
      pairing.base,
      time: session.api.time,
      headers: () => {'Authorization': 'Bearer ${session.token}'},
    );
    addTearDown(authed.close);
    return authed.command(
      path,
      body,
      (m, p, b) => signer.sign(method: m, pathAndQuery: p, body: b),
      method: method,
    );
  }

  test('preview share, remove (with live confirm) and prune match the 1.10 schemas', () async {
    final shared = await session.sharePreview(8000);
    expect(contractErrors('preview-share-result', shared.toJson()), isEmpty);
    expect(shared.port, 8000);
    expect(shared.urls.public, isNotEmpty);
    expect((server.commands.last.method, server.commands.last.path), ('POST', '/m/v1/previews/8000/share'));

    // Removing a live port without confirm is refused with confirm_required and details.state.
    await expectLater(
      session.removePreview(5173),
      throwsA(
        isA<BoxApiException>()
            .having((e) => e.status, 'status', 400)
            .having((e) => e.error.code, 'code', 'confirm_required')
            .having((e) => e.error.details?['state'], 'state', 'up'),
      ),
    );

    final removedLive = await session.removePreview(5173, confirm: true);
    expect(contractErrors('preview-remove-result', removedLive.toJson()), isEmpty);
    expect(removedLive.removed, [5173]);
    expect(server.commands.last.method, 'DELETE');
    expect(server.commands.last.json, {'confirm': true});

    final pruned = await session.prunePreviews();
    expect(contractErrors('preview-remove-result', pruned.toJson()), isEmpty);
    expect(pruned.removed, [8080]);
    expect((server.commands.last.method, server.commands.last.path), ('POST', '/m/v1/previews/prune'));
  });

  test('park, rename parked and forget parked are signed and update the box', () async {
    final parkAck = await session.closeAgent('t3', park: true);
    expect(contractErrors('ack', parkAck.toJson()), isEmpty);
    expect(server.commands.last.json, {'park': true});
    expect(server.box.snapshot.parked.map((p) => p.pinId), contains('p_8d21f4'));

    final renameAck = await session.renameParked('p_8d21f4', 'Mobile UX Polish');
    expect(contractErrors('ack', renameAck.toJson()), isEmpty);
    expect(server.commands.last.method, 'PATCH');
    expect(server.commands.last.json, {'title': 'Mobile UX Polish'});
    expect(server.box.snapshot.parked.firstWhere((p) => p.pinId == 'p_8d21f4').title, 'Mobile UX Polish');

    final forgetAck = await session.forgetParked('p_8d21f4');
    expect(contractErrors('ack', forgetAck.toJson()), isEmpty);
    expect(server.commands.last.method, 'DELETE');
    expect(server.commands.last.json, {'confirm': true});
    expect(server.box.snapshot.parked.map((p) => p.pinId), isNot(contains('p_8d21f4')));
  });

  test('worktree commit, cancel queued merge and resolve match worktree-agent-result', () async {
    final commit = await session.commitWorktree('wt_auth-retry', thenMerge: true, squash: true, clean: false);
    expect(contractErrors('worktree-agent-result', commit.toJson()), isEmpty);
    expect((commit.agentId, commit.queued), ('t1', true));
    expect(server.commands.last.json, {
      'then_merge': {'squash': true, 'clean': false},
    });

    final cancelled = await session.cancelQueuedMerge('wt_auth-retry');
    expect(contractErrors('worktree-agent-result', cancelled.toJson()), isEmpty);
    expect(cancelled.queued, isFalse);
    expect(server.commands.last.method, 'DELETE');
    expect(server.commands.last.body, isEmpty);

    final resolved = await session.resolveWorktree('wt_backoff-cap');
    expect(contractErrors('worktree-agent-result', resolved.toJson()), isEmpty);
    expect((resolved.agentId, resolved.queued), ('t2', false));
    expect(server.box.agent('t2').state, AgentState.working);
  });

  test('repo main actions and merge-all match the 1.10 schemas', () async {
    const repo = 'f_3a9c1e07b2d4f611';
    final pushJob = await session.repoMainAction(repo, RepoMainAction.push);
    expect(pushJob, isNotNull);
    expect(pushJob!.state, PushState.pushing);
    expect(server.commands.last.json, {'action': 'push'});

    final undo = await session.repoMainAction(repo, RepoMainAction.undoMerge);
    expect(undo, isNull);
    expect(server.commands.last.json, {'action': 'undo_merge', 'confirm': true});

    final all = await session.mergeAllWorktrees(repo, squash: true);
    expect(contractErrors('merge-all-result', all.toJson()), isEmpty);
    expect(server.commands.last.json, {'confirm': true, 'squash': true});
    expect(all.merged.map((e) => e.branch), ['retry-jitter']);
    expect(all.queued.map((e) => (e.branch, e.reason)), [('auth-retry', MergeAllReason.waitsForCommit)]);
    expect(all.refused.map((e) => (e.branch, e.reason)), [('backoff-cap', MergeAllReason.conflict)]);
  });

  test('step-up flag travels in the signature when requested', () async {
    await session.prunePreviews(stepUp: true);
    expect(server.commands.last.signature?.stepUp, isTrue);
  });

  test('FakeBoxServer refuses destructive 1.10 writes without confirm: true', () async {
    const repo = 'f_3a9c1e07b2d4f611';
    await session.closeAgent('t3', park: true);
    await expectLater(rawCommand('DELETE', 'parked/p_8d21f4', const {}), refused(400, 'confirm_required'));
    await expectLater(
      rawCommand('POST', 'repos/$repo/main', const {'action': 'undo_merge'}),
      refused(400, 'confirm_required'),
    );
    await expectLater(rawCommand('POST', 'repos/$repo/merge-all', const {}), refused(400, 'confirm_required'));
    await expectLater(
      rawCommand('POST', 'agents/t4/close', const {'park': true, 'drop_pin': true}),
      refused(400, 'bad_body'),
    );
  });
}
