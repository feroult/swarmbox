import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

/// A clock that moves only when told, from the design's 09:43:54.
class _Clock {
  DateTime now = DateTime.utc(2026, 11, 30, 9, 43, 54);
  DateTime call() => now;
}

Matcher _refused(String code) => throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', code));

void main() {
  late _Clock clock;
  late FakeBox box;
  setUp(() {
    clock = _Clock();
    box = FakeBox.design(clock: clock.call);
  });

  test('the demo box says it serves 1.9, and every read it answers is valid against the contract', () {
    expect(box.meta.capabilities, containsAll(FakeBox.readsOf19));
    final reads = <(String, Map<String, Object?>)>[
      ('file-stat', box.fileStat('~/shop-api/README.md').toJson()),
      ('file-stat', box.fileStat('~/shop-api').toJson()),
      ('file-list', box.fileList('~/shop-api').toJson()),
      ('file-text', box.fileRead('~/swarmbox/mobile/app/lib/main.dart').toJson()),
      ('preview-list', box.previews().toJson()),
      for (final p in [UsagePeriod.day, UsagePeriod.week, UsagePeriod.month, UsagePeriod.all])
        ('usage-report', box.usage(period: p).toJson()),
      for (final id in ['wt_retry-jitter', 'wt_auth-retry', 'wt_backoff-cap', 'wt_wt-0340']) ...[
        ('worktree-detail', box.worktreeDetail(id).toJson()),
        ('diff', box.worktreeDiff(id).toJson()),
      ],
    ];
    for (final (schema, json) in reads) {
      expect(contractErrors(schema, json), isEmpty, reason: '$schema: $json');
    }
  });

  test('the tree has a README, a Dart file, a PNG, a JSON and a CSV, each of its category', () {
    final categories = {
      for (final path in [
        '~/shop-api/README.md',
        '~/swarmbox/mobile/app/lib/main.dart',
        '~/shop-api/docs/img/backoff.png',
        '~/shop-api/openapi.json',
        '~/shop-api/data/orders.csv',
      ])
        path.split('.').last: box.fileStat(path).category,
    };
    expect(categories, {
      'md': FileCategory.markdown,
      'dart': FileCategory.code,
      'png': FileCategory.image,
      'json': FileCategory.json,
      'csv': FileCategory.code,
    });
    final png = box.fileRaw('~/shop-api/docs/img/backoff.png');
    expect(png.mime, 'image/png');
    expect(png.bytes.sublist(1, 4), 'PNG'.codeUnits);
  });

  test('a folder lists its folders first, then its files by name', () {
    final names = [for (final e in box.fileList('~/shop-api').entries) e.name];
    expect(names, [
      '.worktrees',
      'data',
      'docs',
      'src',
      'tests',
      '.gitignore',
      'openapi.json',
      'pyproject.toml',
      'README.md',
    ]);
  });

  test('a worktree shows its repository\'s files under its own path', () {
    final list = box.fileList('~/shop-api/.worktrees/retry-jitter/src/payments');
    expect(list.entries.single.path, '~/shop-api/.worktrees/retry-jitter/src/payments/retry.py');
    expect(
      box.fileList('~/shop-api/.worktrees').entries.map((e) => e.name),
      containsAll(['retry-jitter', 'auth-retry']),
    );
  });

  test('a relative path resolves against cwd, and a line suffix is read as its line', () {
    final s = box.fileStat('payments/retry.py:12:3', cwd: '~/shop-api/.worktrees/auth-retry/src');
    expect(s.path, '~/shop-api/.worktrees/auth-retry/src/payments/retry.py');
    expect((s.line, s.col, s.endLine), (12, 3, null));
    final range = box.fileStat('~/shop-api/README.md#L4-L9');
    expect((range.line, range.endLine), (4, 9));
  });

  test('the box\'s refusals: outside the roots, restricted, missing, the wrong kind, not text', () {
    expect(() => box.fileStat('/etc/passwd'), _refused('outside_root'));
    expect(() => box.fileStat('~/../root'), _refused('outside_root'));
    expect(() => box.fileRead('~/.ssh/id_ed25519'), _refused('restricted_path'));
    expect(() => box.fileStat('~/shop-api/nope.txt'), _refused('not_found'));
    expect(() => box.fileList('~/shop-api/README.md'), _refused('not_a_directory'));
    expect(() => box.fileRead('~/shop-api/src'), _refused('not_a_file'));
    expect(() => box.fileRead('~/shop-api/docs/img/backoff.png'), _refused('not_text'));
    expect(() => box.fileStat(''), _refused('missing_path'));
  });

  test('read cuts a text at max and says so', () {
    final t = box.fileRead('~/shop-api/README.md', max: 10);
    expect((t.text, t.truncated), ('# shop-api', true));
    expect(t.size, greaterThan(10));
  });

  test('the previews are one up, one down and one only detected', () {
    final states = [for (final p in box.previews().previews) (p.state, p.shared)];
    expect(states, [(PreviewState.up, true), (PreviewState.down, true), (PreviewState.listening, false)]);
  });

  test('without its previews (the empty demo), the box lists none', () {
    box.hasPreviews = false;
    expect(box.previews().previews, isEmpty);
  });

  test('without its usage (the empty demo), the report counts nothing', () {
    box.hasUsage = false;
    final week = box.usage();
    expect((week.total.cost, week.total.totalTokens), (0.0, 0));
    expect([...week.series, ...week.agents], isEmpty);
    expect(week.firstRecord, isNull);
  });

  test('a usage report sums its series, compares with the span before, and is the same at each reload', () {
    final week = box.usage();
    expect(week.bucket, UsageBucket.day);
    expect(week.series.length, inInclusiveRange(7, 8));
    final sum = week.series.fold(0.0, (s, p) => s + p.cost);
    expect(sum, closeTo(week.total.cost, 0.001));
    expect(week.previous, isNotNull);
    expect(week.total.unpricedTokens, greaterThan(0), reason: 'OpenCode runs a model with no price');
    expect(FakeBox.design(clock: clock.call).usage().toJson(), week.toJson());
    expect(box.usage(period: UsagePeriod.day).bucket, UsageBucket.hour);
    expect(box.usage(period: UsagePeriod.all).previous, isNull);
  });

  test('a worktree\'s detail counts its diff, and its diff is unified text of one file or all', () {
    final d = box.worktreeDetail('wt_retry-jitter');
    expect((d.ahead, d.behind, d.canMerge, d.commits.length), (2, 1, true, 2));
    expect(d.diffstat.files, 3);
    final retry = d.files.firstWhere((f) => f.path == 'src/payments/retry.py');
    expect((retry.added, retry.deleted), (10, 3));
    final one = box.worktreeDiff('wt_retry-jitter', file: 'src/payments/retry.py');
    expect(one.text, startsWith('diff --git a/src/payments/retry.py b/src/payments/retry.py\n'));
    expect(box.worktreeDiff('wt_retry-jitter').text, contains('Binary files /dev/null and b/docs/img/backoff.png'));
    expect(() => box.worktreeDetail('wt_nope'), _refused('no_such_worktree'));
  });

  test('a push runs its hook, sends, and leaves the repository with nothing ahead', () {
    final started = box.pushWorktree('wt_retry-jitter');
    expect((started.job.state, started.job.phase), (PushState.pushing, PushPhase.hook));
    expect(() => box.pushWorktree('wt_retry-jitter'), _refused('push_running'));
    clock.now = clock.now.add(const Duration(seconds: 2));
    expect(box.worktreeDetail('wt_retry-jitter').main.push!.phase, PushPhase.send);
    clock.now = clock.now.add(const Duration(seconds: 2));
    final done = box.worktreeDetail('wt_retry-jitter');
    expect((done.main.push!.state, done.main.push!.commits, done.main.ahead), (PushState.pushed, 2, 0));
    expect(box.snapshot.folders.first.ahead, 0);
  });

  test('a push of a repository with uncommitted changes is refused', () {
    expect(() => box.pushWorktree('wt_wt-0340'), _refused('dirty_base'));
  });

  test('sync merges the base in, and a conflict is a result with its files', () {
    final synced = box.syncWorktree('wt_retry-jitter');
    expect((synced.ok, synced.behind, synced.ahead), (true, 0, 3));
    expect(box.worktreeDetail('wt_retry-jitter').behind, 0);
    final conflict = box.syncWorktree('wt_backoff-cap', rebase: true);
    expect((conflict.ok, conflict.conflict), (false, true));
    expect(conflict.files, ['src/payments/retry.py']);
    expect(() => box.syncWorktree('wt_auth-retry'), _refused('dirty_worktree'));
  });

  test('remove refuses unmerged work unless forced, then the worktree and its tab are gone', () {
    expect(() => box.removeWorktree('wt_retry-jitter'), _refused('unmerged_commits'));
    expect(() => box.removeWorktree('wt_auth-retry'), _refused('dirty_worktree'));
    box.removeWorktree('wt_retry-jitter', force: true);
    expect(box.snapshot.worktrees, isEmpty);
    box.removeWorktree('wt_auth-retry', force: true);
    expect(box.snapshot.agents.map((a) => a.agentId), isNot(contains('t1')));
    expect(() => box.worktreeDetail('wt_auth-retry'), _refused('no_such_worktree'));
  });
}
