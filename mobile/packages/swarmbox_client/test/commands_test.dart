import 'dart:typed_data';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

/// A WAV of [seconds] of silence, 16 kHz mono 16-bit.
Uint8List _wav({double seconds = 0.1}) {
  final samples = (16000 * seconds).round();
  final bytes = ByteData(44 + samples * 2);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  bytes.setUint32(4, 36 + samples * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  ascii(36, 'data');
  return bytes.buffer.asUint8List();
}

void main() {
  late FakeBoxServer server;
  late BoxSession session;
  final moment = DateTime.utc(2026, 11, 30, 9, 43, 54);

  setUp(() async {
    server = await FakeBoxServer.start(FakeBox.design(clock: () => moment))
      ..auth = true;
    addTearDown(server.close);
    session = BoxSession(await pairDevice(server.base, deviceName: 'Phone', platform: 'android'));
    addTearDown(session.close);
  });

  Matcher refused(String code) => throwsA(isA<BoxApiException>().having((e) => e.error.code, 'code', code));

  test('a goal, signed by the device in the box\'s time, with the pointed agent', () async {
    final ack = await session.sendGoal('run the tests here', agentHint: 't1');
    final c = server.commands.single;
    expect((c.path, c.refused, c.deviceId), ('/m/v1/sysop/goals', null, session.pairing.deviceId));
    expect(c.json, {'text': 'run the tests here', 'agent_hint': 't1'});
    expect(c.signature!.stepUp, isFalse);
    expect(ack.goalId, isNotNull);
    final goal = server.box.snapshot.sysop!.goals.last;
    expect((goal.text, goal.targetAgentId, goal.goalId), ('run the tests here', 't1', ack.goalId));
  });

  test('the phone\'s clock off from the box\'s: the box\'s own time is learned and signed with', () async {
    // The fake box lives at the design's moment, not now: every answer says so, and the signature follows it.
    await session.snapshot();
    expect(session.api.time.now().difference(moment).inSeconds.abs(), lessThan(5));
    await session.stop();
    expect(server.commands.single.refused, isNull);
    expect(server.box.snapshot.sysop!.goals.where((g) => g.isLive), isEmpty);
  });

  test('stale_signature is tried once more with a fresh ts, from the box\'s clock in that answer', () async {
    await session.login();
    session.api.time.learn(moment.add(const Duration(hours: 1))); // as if the box had said another time
    expect((await session.sendGoal('again')).ok, isTrue);
    expect([for (final c in server.commands) c.refused], ['stale_signature', null]);
    expect(server.box.snapshot.sysop!.goals.where((g) => g.text == 'again'), hasLength(1));
  });

  test('allow of a high risk needs step-up; without it nothing is decided', () async {
    await expectLater(session.decide('ap_9', allow: true), refused('step_up_required'));
    expect(server.box.snapshot.pending.approvals, hasLength(1));
    await session.decide('ap_9', allow: true, stepUp: true);
    expect(server.commands.last.signature!.stepUp, isTrue);
    expect(server.box.snapshot.pending.approvals, isEmpty);
    await expectLater(session.decide('ap_9', allow: false), refused('approval_expired'));
  });

  test('cancel needs no step-up', () async {
    await session.decide('ap_9', allow: false);
    expect(server.box.snapshot.pending.approvals, isEmpty);
  });

  test('a question answered by an option\'s text; answered twice is already_decided', () async {
    server.box.ask(
      const Question(
        questionId: 'q7',
        goalId: 'g42',
        text: 'Which shell?',
        options: ['shop-api', 'podman'],
        state: QuestionState.pending,
      ),
    );
    await session.answer('q7', 'podman');
    expect(server.commands.single.json, {'answer': 'podman'});
    await expectLater(session.answer('q7', 'podman'), refused('already_decided'));
  });

  test('send into a blocked agent needs step-up, and answers its dialog', () async {
    await expectLater(session.send('t2', SendMode.input, '1'), refused('step_up_required'));
    await session.send('t2', SendMode.input, '1', stepUp: true);
    expect(server.box.agent('t2').state, AgentState.working);
    await session.send('t3', SendMode.run, 'make test');
    expect(server.commands.last.json, {'mode': 'run', 'text': 'make test'});
  });

  test('a summary asked for comes to the agent', () async {
    await session.requestSummary('t1');
    expect(server.box.agent('t1').summary!.trigger, SummaryTrigger.asked);
  });

  test('the screen, and 304 as unchanged', () async {
    final screen = (await session.screen('t2', lines: 40))!;
    expect(screen.lines, contains('  Do you want to proceed?'));
    expect(server.screenRequests.last.queryParameters, {'lines': '40'});
    expect(await session.screen('t2', since: screen.sig), isNull);
  });

  test('a recording: audio/wav, signed over its bytes, the hint in the query; the words become a goal', () async {
    final result = await session.sendVoice(_wav(), agentHint: 't1');
    expect((result.ok, result.state), (true, VoiceState.sent));
    final c = server.commands.single;
    expect((c.contentType, c.query['agent_hint'], c.refused), ('audio/wav', 't1', null));
    final goal = server.box.snapshot.sysop!.goals.last;
    expect((goal.text, goal.source, goal.targetAgentId), ('run the tests here', GoalSource.appVoice, 't1'));
  });

  test('the voice service\'s 503 answers are results, not errors', () async {
    for (final state in [VoiceState.nothingHeard, VoiceState.noListener, VoiceState.busy]) {
      server.voiceAnswer = state;
      final result = await session.sendVoice(_wav());
      expect((result.ok, result.state), (false, state));
    }
  });

  test('a box without voice says voice_unavailable', () async {
    await server.close();
    server =
        await FakeBoxServer.start(
            FakeBox(
              snapshot: FakeBox.design().snapshot,
              meta: FakeBox.design().meta.copyWith(capabilities: {'sysop'}),
            ),
          )
          ..auth = true;
    final other = BoxSession(await pairDevice(server.base, deviceName: 'Phone', platform: 'android'));
    addTearDown(other.close);
    await expectLater(other.sendVoice(_wav()), refused('voice_unavailable'));
  });

  test('a replayed signature is refused, and a wrong key is bad_signature', () async {
    // Replay: the same header twice, through the raw API.
    String? header;
    final api = BoxApi(server.base, headers: () => {'Authorization': 'Bearer ${session.token}'});
    addTearDown(api.close);
    await session.login();
    final signer = CommandSigner(
      key: session.pairing.key,
      deviceId: session.pairing.deviceId,
      boxId: session.pairing.boxId,
      now: () => moment,
    );
    String sign(String m, String p, Uint8List b) => header ??= signer.sign(method: m, pathAndQuery: p, body: b);
    await api.command('sysop/stop', const {}, sign);
    await expectLater(api.command('sysop/stop', const {}, sign), refused('idempotency_conflict'));
    final stranger = CommandSigner(
      key: DeviceKey.generate(),
      deviceId: session.pairing.deviceId,
      boxId: 'bx',
      now: () => moment,
    );
    await expectLater(
      api.command('sysop/stop', const {}, (m, p, b) => stranger.sign(method: m, pathAndQuery: p, body: b)),
      refused('bad_signature'),
    );
  });

  test('a ts a minute and more from the box\'s clock is stale', () async {
    final api = BoxApi(server.base, headers: () => {'Authorization': 'Bearer ${session.token}'});
    addTearDown(api.close);
    await session.login();
    final late = CommandSigner(
      key: session.pairing.key,
      deviceId: session.pairing.deviceId,
      boxId: session.pairing.boxId,
      now: () => moment.add(const Duration(seconds: 61)),
    );
    await expectLater(
      api.command('sysop/stop', const {}, (m, p, b) => late.sign(method: m, pathAndQuery: p, body: b)),
      refused('stale_signature'),
    );
  });

  test('a command is never retried on its own: a refusal comes back once', () async {
    server.failures.add((503, 'sysop_down', true));
    await expectLater(session.sendGoal('hello'), refused('sysop_down'));
    expect(server.commands, isEmpty, reason: 'the failure answered before the route');
    expect(server.box.snapshot.sysop!.goals.where((g) => g.text == 'hello'), isEmpty);
  });
  group('deterministic commands (1.7)', () {
    test('createAgent opens a tab; its id comes back', () async {
      final r = await session.createAgent(kind: 'shell', cwd: '~/shop-api', title: 'Logs');
      final c = server.commands.single;
      expect((c.path, c.refused), ('/m/v1/agents', null));
      expect(c.json, {'kind': 'shell', 'cwd': '~/shop-api', 'title': 'Logs'});
      expect(server.box.agent(r.agentId).title, 'Logs');
    });

    test('createAgent with new_folder sends it, and a folder already there is folder_exists (1.18)', () async {
      await session.createAgent(kind: 'claude', cwd: '~/billing', newFolder: const NewFolderRequest(gitInit: true));
      expect(server.commands.single.json, {
        'kind': 'claude',
        'cwd': '~/billing',
        'new_folder': {'git_init': true},
      });
      expect(server.box.snapshot.folders.where((f) => f.path == '~/billing'), hasLength(1));
      await expectLater(
        session.createAgent(kind: 'claude', cwd: '~/billing', newFolder: const NewFolderRequest(gitInit: true)),
        refused('folder_exists'),
      );
    });

    test('close, rename and interrupt', () async {
      await session.renameAgent('t3', 'Renamed');
      expect(server.box.agent('t3').title, 'Renamed');
      await session.interruptAgent('t1');
      expect(server.box.agent('t1').state, AgentState.idle);
      await session.closeAgent('t3', dropPin: true);
      expect(server.commands.last.json, {'drop_pin': true});
      expect(server.box.snapshot.agents.where((a) => a.agentId == 't3'), isEmpty);
    });

    test('a dialog answered in one gesture with step-up; a stale one is dialog_expired', () async {
      const dialog = DialogDescriptor(
        dialogId: 'dlg_t2_1',
        kind: DialogKind.permission,
        title: 'Run it',
        risk: Risk.medium,
        options: [DialogOption(id: 'allow_once', label: 'Allow once', style: DialogOptionStyle.primary)],
      );
      server.box.emit(
        const EventData.agentDialogOpened(AgentDialogOpened(agentId: 't2', dialog: dialog)),
        subject: const EventSubject(agentId: 't2'),
      );
      await expectLater(session.respondDialog('t2', 'allow_once', dialogId: 'dlg_t2_1'), refused('step_up_required'));
      await session.respondDialog('t2', 'allow_once', dialogId: 'dlg_t2_1', stepUp: true);
      final c = server.commands.last;
      expect((c.path, c.signature!.stepUp), ('/m/v1/agents/t2/dialog/allow_once', true));
      expect(c.json, {'dialog_id': 'dlg_t2_1'});
      expect(server.box.agent('t2').dialog, isNull);
      await expectLater(
        session.respondDialog('t2', 'allow_once', dialogId: 'dlg_t2_1', stepUp: true),
        refused('dialog_expired'),
      );
    });

    test('a parked session wakes with no goal', () async {
      final r = await session.wakeParked('p_5f3a90');
      expect((r.ok, r.alreadyLive, r.goalId), (true, false, null));
      expect(server.box.snapshot.parked, isEmpty);
      expect(server.box.snapshot.sysop!.goals.where((g) => g.text.contains('wake')), isEmpty);
    });

    test('a clean merge, and a conflict as a result', () async {
      server.box.emit(
        EventData.worktreeUpdated(
          server.box.snapshot.worktrees.single.copyWith(worktreeId: 'wt_c', canMerge: false, conflicts: 1),
        ),
      );
      final bad = await session.mergeWorktree('wt_c');
      expect((bad.ok, bad.merged, bad.conflict), (false, false, true));
      expect(bad.files, ['conflict-1']);
      final good = await session.mergeWorktree('wt_retry-jitter', squash: true);
      expect((good.ok, good.merged), (true, true));
      expect(server.commands.last.json, {'squash': true});
    });

    test('reset and config (PATCH)', () async {
      await session.updateSysopConfig(Autonomy.confirmAll);
      expect(server.box.snapshot.sysop!.autonomy, Autonomy.confirmAll);
      expect(server.commands.last.json, {'autonomy': 'confirm-all'});
      await session.resetSysop();
      expect(server.box.snapshot.sysop!.sentence, 'new conversation');
    });

    test('a transcription makes no goal, and every call (a retry too) has a new key', () async {
      server.voiceConfidence = 0.5;
      final goals = server.box.snapshot.sysop!.goals.length;
      final r = await session.transcribeVoice(_wav(), agentHint: 't1');
      expect((r.text, r.confidence, r.riskyHint), ('run the tests here', 0.5, false));
      await session.transcribeVoice(_wav());
      expect(server.box.snapshot.sysop!.goals, hasLength(goals));
      final keys = server.commands.map((c) => c.signature!.key).toSet();
      expect(keys, hasLength(2));
      expect(server.commands.first.query['agent_hint'], 't1');
    });
  });
}
