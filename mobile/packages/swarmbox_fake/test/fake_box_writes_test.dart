import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

/// The demo box's 1.10 writes (04 §4.8): stateful previews, park/rename/forget, commit-then-merge with delay, resolve,
/// main actions with a phased push job, and merge-all.
void main() {
  Matcher refused(String code) => throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', code));

  test('design meta advertises api 1.18, the 1.10 writes, the terminal stream, the 1.14 and 1.18 capabilities', () {
    final box = FakeBox.design();
    addTearDown(box.close);
    expect(box.meta.apiVersion, '1.18');
    expect(
      box.meta.capabilities,
      containsAll({
        ...FakeBox.writesOf110,
        ...FakeBox.streamOf113,
        ...FakeBox.sysopOf114,
        ...FakeBox.adminOf114,
        ...FakeBox.newFolderOf118,
      }),
    );
  });

  test('share moves a detected server to Shared; remove and prune drop down ones', () {
    final box = FakeBox.design();
    addTearDown(box.close);

    // Detected 8000 -> Shared.
    final shared = box.sharePreview(8000);
    expect(shared.port, 8000);
    expect(shared.urls.public, isNotEmpty);
    expect(box.previews().previews.firstWhere((p) => p.port == 8000).shared, isTrue);

    // Live 5173 refuses without confirm, then returns to Detected when confirmed.
    expect(() => box.removePreview(5173), refused('confirm_required'));
    final stopped = box.removePreview(5173, confirm: true);
    expect(stopped.removed, [5173]);
    expect(box.previews().previews.firstWhere((p) => p.port == 5173).shared, isFalse);

    // Prune drops down 8080; a second prune removes nothing.
    final pruned = box.prunePreviews();
    expect(pruned.removed, [8080]);
    expect(box.previews().previews.any((p) => p.port == 8080), isFalse);
    expect(box.prunePreviews().removed, isEmpty);
  });

  test('park moves an agent to Parked; rename and forget update it', () {
    final box = FakeBox.design();
    addTearDown(box.close);

    // Parking an unpinned agent mints a pin id and adds it to parked.
    final fresh = box.createAgent(kind: 'claude', title: 'Fresh agent');
    box.closeAgent(fresh.agentId, park: true);
    final parked = box.snapshot.parked.firstWhere((p) => p.title == 'Fresh agent');
    expect(box.snapshot.agents.any((a) => a.agentId == fresh.agentId), isFalse);

    box.renameParked(parked.pinId, 'Renamed agent');
    expect(box.snapshot.parked.firstWhere((p) => p.pinId == parked.pinId).title, 'Renamed agent');

    expect(() => box.forgetParked(parked.pinId, confirm: false), refused('confirm_required'));
    box.forgetParked(parked.pinId);
    expect(box.snapshot.parked.any((p) => p.pinId == parked.pinId), isFalse);
  });

  test('commit with thenMerge ends merged after the delay; cancel prevents it', () async {
    final box = FakeBox(
      snapshot: FakeBox.design().snapshot,
      meta: FakeBox.design().meta,
      commitMergeDelay: const Duration(milliseconds: 25),
    );
    addTearDown(box.close);

    final queued = box.commitWorktree('wt_auth-retry', thenMerge: true);
    expect((queued.agentId, queued.queued), ('t1', true));
    final cancelled = box.cancelQueuedMerge('wt_auth-retry');
    expect(cancelled.queued, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.worktreeDetail('wt_auth-retry').uncommitted, 1);

    // Queue again and let it finish.
    box.commitWorktree('wt_auth-retry', thenMerge: true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(() => box.worktreeDetail('wt_auth-retry'), refused('no_such_worktree'));
    expect(box.agent('t1').state, AgentState.done);
  });

  test('resolve starts the worktree agent', () {
    final box = FakeBox.design();
    addTearDown(box.close);

    expect(box.agent('t2').state, AgentState.blocked);
    final res = box.resolveWorktree('wt_backoff-cap');
    expect((res.agentId, res.queued), ('t2', false));
    expect(box.agent('t2').state, AgentState.working);
  });

  test('main actions run a fake push job with hook and send phases', () {
    var now = DateTime.utc(2026, 11, 30, 9, 43, 54);
    final box = FakeBox.design(clock: () => now);
    addTearDown(box.close);

    const repo = 'f_3a9c1e07b2d4f611';
    expect(box.repoMainAction(repo, RepoMainAction.verifyAndPush), isNull);
    final atHook = box.worktreeDetail('wt_retry-jitter').main.push!;
    expect((atHook.state, atHook.phase), (PushState.pushing, PushPhase.hook));

    now = now.add(const Duration(seconds: 2));
    final atSend = box.worktreeDetail('wt_retry-jitter').main.push!;
    expect((atSend.state, atSend.phase), (PushState.pushing, PushPhase.send));

    now = now.add(const Duration(seconds: 2));
    final done = box.worktreeDetail('wt_retry-jitter').main.push!;
    expect(done.state, PushState.pushed);
  });

  test('merge all reports one merged, one queued and one refused on shop-api', () {
    final box = FakeBox.design();
    addTearDown(box.close);

    const repo = 'f_3a9c1e07b2d4f611';
    expect(() => box.mergeAllWorktrees(repo, confirm: false), refused('confirm_required'));
    final res = box.mergeAllWorktrees(repo);
    expect(res.merged.map((e) => e.branch), ['retry-jitter']);
    expect(res.queued.map((e) => (e.branch, e.reason)), [('auth-retry', MergeAllReason.waitsForCommit)]);
    expect(res.refused.map((e) => (e.branch, e.reason)), [('backoff-cap', MergeAllReason.conflict)]);
  });
}
