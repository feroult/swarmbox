import 'dart:typed_data';

import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

/// The demo box's 1.14 (04 §4.11): the sysop's settings and activity, a context that is rewritten, uploads, and the box
/// administration acted out by the clock: jobs through their phases, a stack waiting for trust, packages, addons, two
/// local models and a restart that goes and comes back. Every answer is the contract's.
void main() {
  late FakeBox box;
  late DateTime now;

  setUp(() {
    now = DateTime.utc(2026, 12, 6, 10);
    box = FakeBox.design(clock: () => now);
    addTearDown(box.close);
  });

  Matcher refused(String code) => throwsA(isA<FakeBoxRefusal>().having((r) => r.error.code, 'code', code));

  /// The clock moves on by [phases] of the administration's jobs.
  void after(int phases) => now = now.add(box.adminStep * phases);

  test('the sysop settings change what meta says, within what the box offers', () {
    box.updateSysopSettings(const UpdateSysopConfigRequest(brain: 'codex', countdown: 8, summaries: SummariesMode.off));
    final sysop = box.meta.sysop!;
    expect((sysop.brain, sysop.countdown, sysop.summaries), ('codex', 8, SummariesMode.off));
    expect(contractErrors('meta', box.meta.toJson()), isEmpty);
    expect(() => box.updateSysopSettings(const UpdateSysopConfigRequest(brain: 'custom')), refused('bad_body'));
    expect(() => box.updateSysopSettings(const UpdateSysopConfigRequest(countdown: 31)), refused('bad_body'));
  });

  test('two automations, one paused: resume, then a confirmed cancel ends it', () {
    final list = box.automations();
    expect(contractErrors('automation-list', list.toJson()), isEmpty);
    expect(list.automations.map((a) => a.state), [AutomationState.active, AutomationState.paused]);
    box.automationAction('a2', AutomationAction.resume);
    expect(box.automations().automations.last.state, AutomationState.active);
    expect(() => box.automationAction('a1', AutomationAction.cancel), refused('confirm_required'));
    box.automationAction('a1', AutomationAction.cancel, confirm: true);
    expect(box.automations().automations.first.state, AutomationState.ended);
    expect(contractErrors('automation-list', box.automations().toJson()), isEmpty);
  });

  test('three notes; a confirmed delete leaves two', () {
    expect(contractErrors('sysop-note-list', box.sysopNotes().toJson()), isEmpty);
    expect(box.sysopNotes().notes, hasLength(3));
    expect(() => box.deleteSysopNote('style'), refused('confirm_required'));
    box.deleteSysopNote('style', confirm: true);
    expect(box.sysopNotes().notes.map((n) => n.name), ['deploy-rules', 'shop-api']);
  });

  test('sysop events filter by repo and time', () {
    final all = box.sysopEvents();
    expect(contractErrors('sysop-event-list', all.toJson()), isEmpty);
    expect(all.events, hasLength(3));
    expect(box.sysopEvents(since: all.events[1].ts).events, hasLength(1));
    expect(box.sysopEvents(repo: 'docs').events, isEmpty);
  });

  test('a context is read, rewritten, and ready again once written', () {
    const repo = 'f_3a9c1e07b2d4f611';
    final ready = box.repoContext(repo);
    expect(contractErrors('repo-context', ready.toJson()), isEmpty);
    expect((ready.state, ready.name), (RepoContextState.ready, 'shop-api'));
    expect(ready.text, isNotEmpty);
    box.rewriteRepoContext(repo);
    expect(box.repoContext(repo).state, RepoContextState.writing);
    expect(box.snapshot.folders.first.context?.state, RepoContextState.writing);
    now = now.add(box.contextWriteTime);
    final again = box.repoContext(repo);
    expect((again.state, again.writtenAt), (RepoContextState.ready, now));
    expect(box.snapshot.folders.first.context?.state, RepoContextState.ready);
  });

  test('an upload gives a box path; an empty one or a folder in its name is refused', () {
    final image = box.upload(Uint8List.fromList([1, 2, 3]), mime: 'image/png');
    expect(contractErrors('upload-result', image.toJson()), isEmpty);
    expect(box.uploads, {image.path});
    expect(() => box.upload(Uint8List(0), mime: 'image/png'), refused('empty_upload'));
    expect(() => box.upload(Uint8List(1), mime: 'text/plain', filename: '../x'), refused('bad_filename'));
  });

  test('a stack waits for trust; trusting it is a job through its phases that ends trusted and built', () {
    final stacks = box.stacks();
    expect(contractErrors('stack-list', stacks.toJson()), isEmpty);
    final waiting = stacks.projects.where((p) => !p.trusted).single;
    final started = box.stackProject(waiting.path, StackProjectAction.trust);
    expect(contractErrors('job', started.toJson()), isEmpty);
    expect((started.job.state, started.job.phase), (JobState.running, 'trust'));
    expect(box.stacks().runningJob?.id, started.job.id);
    after(2);
    final mid = box.job(started.job.id).job;
    expect(mid.phases.map((p) => p.state), [
      JobPhaseState.ok,
      JobPhaseState.ok,
      JobPhaseState.running,
      JobPhaseState.pending,
    ]);
    expect(mid.logTail.trim().split('\n'), hasLength(3));
    after(2);
    final done = box.job(started.job.id);
    expect(contractErrors('job', done.toJson()), isEmpty);
    expect(done.job.state, JobState.ok);
    expect(done.job.endedAt, isNotNull);
    expect(box.stacks().projects.firstWhere((p) => p.path == waiting.path).built, isTrue);
  });

  test('one job of a kind at a time: job_busy carries the running one', () {
    final first = box.stackGc(confirm: true);
    expect(
      () => box.packageAction('htop', PackageAction.add),
      throwsA(
        isA<FakeBoxRefusal>()
            .having((r) => r.error.code, 'code', 'job_busy')
            .having((r) => (r.error.details?['job'] as Map?)?['id'], 'job', first.job.id),
      ),
    );
  });

  test('a cancellable job is cancelled with confirm; an ended one is not cancellable', () {
    final add = box.packageAction('htop', PackageAction.add);
    expect(() => box.cancelJob(add.job.id), refused('confirm_required'));
    final cancelled = box.cancelJob(add.job.id, confirm: true);
    expect(contractErrors('job', cancelled.toJson()), isEmpty);
    expect((cancelled.job.state, cancelled.job.error), (JobState.cancelled, 'job_cancelled'));
    after(5);
    expect(box.packages().packages.any((p) => p.name == 'htop'), isFalse);
    expect(() => box.cancelJob(add.job.id, confirm: true), refused('job_not_cancellable'));
  });

  test('packages: search, add with a job, remove only with confirm', () {
    final hits = box.searchPackages('sql');
    expect(contractErrors('package-search-result', hits.toJson()), isEmpty);
    expect(hits.results.map((h) => h.name), ['postgresql_17', 'sqlite']);
    expect(() => box.searchPackages(' '), refused('bad_search'));
    box.packageAction('sqlite', PackageAction.add);
    after(3);
    expect(contractErrors('package-list', box.packages().toJson()), isEmpty);
    expect(box.packages().packages.map((p) => p.name), contains('sqlite'));
    expect(box.searchPackages('sqlite').results.single.installed, isTrue);
    expect(() => box.packageAction('jq', PackageAction.remove), refused('confirm_required'));
  });

  test('addons: turning one off is a job that says the service restarts; a required one is refused', () {
    expect(contractErrors('addon-list', box.addons().toJson()), isEmpty);
    final off = box.addonAction('voice', AddonAction.disable);
    expect(off.job.key, 'addon:voice');
    expect(off.job.phases.map((p) => p.name), ['remove', 'restart']);
    after(2);
    expect(box.addons().addons.firstWhere((a) => a.name == 'voice').installed, isFalse);
    expect(() => box.addonAction('claude', AddonAction.disable), refused('addon_remove_refused'));
  });

  test('two local models, one loaded: load is a job, default and unload are at once, the default cannot go', () {
    final models = box.models();
    expect(contractErrors('model-list', models.toJson()), isEmpty);
    expect((models.models.length, models.loadedModel), (2, 'qwen3-8b'));
    box.modelAction('qwen3-4b', ModelAction.load);
    after(2);
    expect(box.models().loadedModel, 'qwen3-4b');
    expect(box.modelAction('qwen3-4b', ModelAction.makeDefault), isNull);
    expect(box.models().activeModel, 'qwen3-4b');
    expect(box.modelAction('qwen3-4b', ModelAction.unload), isNull);
    expect(box.models().loadedModel, isNull);
    expect(() => box.modelAction('qwen3-8b', ModelAction.remove), refused('confirm_required'));
    expect(() => box.modelAction('qwen3-4b', ModelAction.remove, confirm: true), refused('model_in_use'));
  });

  test('a model search says what fits; adding one downloads it into the catalogue', () {
    final found = box.searchModels('qwen3');
    expect(contractErrors('model-search-result', found.toJson()), isEmpty);
    expect(found.results.map((h) => h.fits), [true, true, false]);
    final add = box.addModel(found.results[1].ref!);
    expect(add.job.target, 'qwen3-14b-q4_k_m');
    after(3);
    expect(box.models().models.map((m) => m.id), contains('qwen3-14b-q4_k_m'));
    expect(() => box.addModel('https://example.com/x.bin'), refused('bad_model_ref'));
  });

  test('a restart answers first, then the box is down for a while, then back', () {
    expect(() => box.restartBox(), refused('confirm_required'));
    final r = box.restartBox(confirm: true);
    expect((r.job.key, r.job.action), ('box', 'restart'));
    expect(box.restarting, isFalse);
    now = now.add(box.restartDelay);
    expect(box.restarting, isTrue);
    now = now.add(box.restartDowntime);
    expect(box.restarting, isFalse);
  });

  test('every job the box lists is the contract\'s, running first', () {
    box
      ..stackGc(confirm: true)
      ..addonAction('opencode', AddonAction.enable);
    after(1);
    final jobs = box.jobs();
    expect(contractErrors('job-list', jobs.toJson()), isEmpty);
    expect(jobs.jobs.map((j) => j.state), [JobState.running, JobState.ok]);
  });
}
