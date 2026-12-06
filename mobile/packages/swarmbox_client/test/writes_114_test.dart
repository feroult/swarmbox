import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

import 'support/contract.dart';

/// m-v1 1.14 (04 §4.11) through a paired session: the sysop's settings and activity, a repository's context, uploads,
/// and the box administration, each signed (the administration with step-up), schema-checked, and refused by
/// `FakeBoxServer` as the box refuses it.
void main() {
  late FakeBoxServer server;
  late BoxSession session;
  late Pairing pairing;
  late DateTime now;

  setUp(() async {
    now = DateTime.utc(2026, 12, 6, 10);
    server = await FakeBoxServer.start(FakeBox.design(clock: () => now))
      ..auth = true;
    addTearDown(server.close);
    pairing = await pairDevice(server.base, deviceName: 'Phone', platform: 'ios');
    session = BoxSession(pairing);
    addTearDown(session.close);
  });

  Matcher refused(int status, String code) =>
      throwsA(isA<BoxApiException>().having((e) => (e.status, e.error.code), 'status and code', (status, code)));

  /// A command as the session would send it, with the body the test chooses (a missing confirm, no step-up).
  Future<CommandAck> raw(String method, String path, Map<String, Object?>? body, {bool stepUp = true}) async {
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
      (m, p, b) => signer.sign(method: m, pathAndQuery: p, body: b, stepUp: stepUp),
      method: method,
    );
  }

  test('the sysop settings travel as PATCH /sysop/config and meta says them', () async {
    final request = const UpdateSysopConfigRequest(model: 'claude-opus-4-6', autoname: false, countdown: 2);
    expect(contractErrors('sysop-config-request', request.toJson()), isEmpty);
    await session.updateSysopSettings(request);
    expect(server.commands.last.method, 'PATCH');
    expect(server.commands.last.json, request.toJson());
    final sysop = (await session.api.meta()).sysop!;
    expect((sysop.model, sysop.autoname, sysop.countdown), ('claude-opus-4-6', false, 2));
    await expectLater(
      session.updateSysopSettings(const UpdateSysopConfigRequest(brain: 'custom')),
      refused(400, 'bad_body'),
    );
  });

  test('activity: events, automations and notes; pause, cancel and delete as the box takes them', () async {
    expect(contractErrors('sysop-event-list', (await session.sysopEvents(repo: 'shop-api')).toJson()), isEmpty);
    expect(server.readRequests.last.queryParameters, {'repo': 'shop-api'});
    expect(contractErrors('automation-list', (await session.automations()).toJson()), isEmpty);
    await session.automationAction('a1', AutomationAction.pause);
    expect(server.commands.last.json, {'action': 'pause'});
    await session.automationAction('a2', AutomationAction.cancel);
    expect(server.commands.last.json, {'action': 'cancel', 'confirm': true});
    expect((await session.automations()).automations.map((a) => a.state), [
      AutomationState.paused,
      AutomationState.ended,
    ]);
    expect(contractErrors('sysop-note-list', (await session.sysopNotes()).toJson()), isEmpty);
    await session.deleteSysopNote('style');
    expect(server.commands.last.method, 'DELETE');
    expect(server.commands.last.json, {'confirm': true});
    expect((await session.sysopNotes()).notes, hasLength(2));
  });

  test('a context is read, rewritten (202), and ready once written', () async {
    const repo = 'f_3a9c1e07b2d4f611';
    expect(contractErrors('repo-context', (await session.repoContext(repo)).toJson()), isEmpty);
    await session.rewriteRepoContext(repo);
    expect((await session.repoContext(repo)).state, RepoContextState.writing);
    now = now.add(server.box.contextWriteTime);
    expect((await session.repoContext(repo)).state, RepoContextState.ready);
    await expectLater(session.repoContext('f_nope'), refused(404, 'no_such_repo'));
  });

  test('an upload is signed over its bytes and named in send', () async {
    final up = await session.upload(Uint8List.fromList(utf8.encode('crash')), mime: 'text/plain', filename: 'log.txt');
    expect(contractErrors('upload-result', up.toJson()), isEmpty);
    expect((up.path, server.commands.last.contentType), ('/tmp/swarmbox-uploads/log.txt', 'text/plain'));
    await session.send('t4', SendMode.run, 'look at this', attachments: [up.path]);
    expect(server.commands.last.json['attachments'], [up.path]);
    await expectLater(session.send('t4', SendMode.run, 'x', attachments: ['/etc/passwd']), refused(400, 'bad_body'));
  });

  test('every administration write is signed with step-up; without it, or without the scope, it is refused', () async {
    await session.stackGc();
    expect(server.commands.last.signature?.stepUp, isTrue);
    await expectLater(raw('POST', 'stacks/gc', {'confirm': true}, stepUp: false), refused(403, 'step_up_required'));
    server.adminScope = false;
    await expectLater(session.stacks(), refused(403, 'scope_denied'));
    await expectLater(session.packageAction('htop', PackageAction.add), refused(403, 'scope_denied'));
  });

  test('a destructive administration write without confirm: true is refused confirm_required', () async {
    final job = await session.packageAction('sqlite', PackageAction.add);
    for (final (path, body) in [
      ('jobs/${job.id}/cancel', <String, Object?>{}),
      ('box/restart', <String, Object?>{}),
      ('stacks/gc', <String, Object?>{'confirm': false}),
      ('packages/jq', <String, Object?>{'action': 'remove'}),
      ('models/qwen3-4b', <String, Object?>{'action': 'remove'}),
      ('models/engine', <String, Object?>{'action': 'reset'}),
      ('sysop/automations/a1', <String, Object?>{'action': 'cancel'}),
    ]) {
      await expectLater(raw('POST', path, body), refused(400, 'confirm_required'), reason: path);
    }
    await expectLater(raw('DELETE', 'sysop/notes/style', const {}), refused(400, 'confirm_required'));
  });

  test('a stack waiting for trust: the trust job is followed through its phases until done', () async {
    final stacks = await session.stacks();
    expect(contractErrors('stack-list', stacks.toJson()), isEmpty);
    final waiting = stacks.projects.firstWhere((p) => !p.trusted);
    final started = await session.stackProject(waiting.path, StackProjectAction.trust);
    expect(server.commands.last.json, {'path': waiting.path, 'action': 'trust'});
    final seen = <AdminJob>[];
    await for (final j in session.followJob(started.id, every: Duration.zero)) {
      expect(
        contractErrors('job', {'server_time': '2026-12-06T10:00:00Z', 'seq': 'e7:1', 'ok': true, 'job': j.toJson()}),
        isEmpty,
      );
      seen.add(j);
      now = now.add(server.box.adminStep);
    }
    expect(seen.map((j) => j.phase), ['trust', 'evaluate', 'building', 'ready', null]);
    expect(seen.last.state, JobState.ok);
    expect((await session.stacks()).projects.firstWhere((p) => p.path == waiting.path).trusted, isTrue);
  });

  test('a second job of the stacks is job_busy, with the running one; a cancel ends it', () async {
    final add = await session.packageAction('htop', PackageAction.add);
    await expectLater(
      session.stackGc(),
      throwsA(
        isA<BoxApiException>()
            .having((e) => e.error.code, 'code', 'job_busy')
            .having((e) => (e.error.details?['job'] as Map?)?['id'], 'job', add.id),
      ),
    );
    final cancelled = await session.cancelJob(add.id);
    expect(cancelled.state, JobState.cancelled);
    expect(server.commands.last.json, {'confirm': true});
    expect(contractErrors('job-list', (await session.jobs()).toJson()), isEmpty);
  });

  test('packages, addons and models: lists, searches and writes are the contract\'s', () async {
    expect(contractErrors('package-list', (await session.packages()).toJson()), isEmpty);
    final found = await session.searchPackages('kube');
    expect(contractErrors('package-search-result', found.toJson()), isEmpty);
    expect(server.readRequests.last.queryParameters, {'q': 'kube'});
    expect(contractErrors('addon-list', (await session.addons()).toJson()), isEmpty);
    final addon = await session.addonAction('opencode', AddonAction.enable);
    expect((addon.key, addon.action), ('addon:opencode', 'enable'));
    now = now.add(server.box.adminStep);
    expect(contractErrors('model-list', (await session.models()).toJson()), isEmpty);
    final hits = await session.searchModels('gemma');
    expect(contractErrors('model-search-result', hits.toJson()), isEmpty);
    final add = await session.addModel(hits.results.single.ref!, name: 'gemma-12b');
    expect(add.target, 'gemma-12b');
    expect(server.commands.last.json, {'ref': hits.results.single.ref, 'name': 'gemma-12b'});
    now = now.add(server.box.adminStep * 3);
    expect(await session.modelAction('gemma-12b', ModelAction.makeDefault), isNull);
    expect(server.commands.last.json, {'action': 'default'});
    final load = await session.modelAction('gemma-12b', ModelAction.load);
    expect(load?.action, 'load');
    expect(await session.modelEngine(ModelEngineAction.reset), isNull);
    expect(server.commands.last.json, {'action': 'reset', 'confirm': true});
  });

  test('a restart answers, then the box is down (no socket, a page in front of it), then back', () async {
    final job = await session.restartBox();
    expect((job.key, job.action), ('box', 'restart'));
    expect(server.commands.last.json, {'confirm': true});
    now = now.add(server.box.restartDelay);
    final client = HttpClient();
    addTearDown(client.close);
    Future<int> status() async {
      final r = await (await client.getUrl(server.base.replace(path: '/m/v1/meta'))).close();
      await r.drain<void>();
      return r.statusCode;
    }

    expect(await status(), 502);
    now = now.add(server.box.restartDowntime);
    expect(await status(), 200);
  });
}
