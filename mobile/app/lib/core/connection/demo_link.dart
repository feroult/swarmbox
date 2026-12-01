import 'dart:async';
import 'dart:typed_data';

import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_link.dart';
import 'link_status.dart';

/// The demo mode's box: the design's fake box, kept alive by a [DemoScript] beat (no beat in tests, which drive [box]).
class DemoLink implements BoxLink {
  DemoLink({FakeBox? box, Duration? beat}) : box = box ?? FakeBox.design() {
    if (beat != null) {
      final script = DemoScript(this.box);
      _timer = Timer.periodic(beat, (_) => script.beat());
    }
  }

  /// The fake box behind the link: tests script it directly.
  final FakeBox box;
  Timer? _timer;

  @override
  LinkKind get kind => LinkKind.demo;

  @override
  BoxMeta get meta => box.meta;

  /// The demo box is in memory: always live.
  @override
  late final LinkStatus status = LinkStatus(LinkHealth.live, since: box.meta.serverTime, lastLive: box.meta.serverTime);

  @override
  Stream<LinkStatus> get statusChanges => const Stream.empty();

  @override
  void wake() {}

  @override
  Future<void> retry() async {}

  @override
  Snapshot get snapshot => box.snapshot;

  @override
  Stream<Snapshot> get changes => box.events.map((_) => box.snapshot);

  @override
  Set<String> get capabilities => box.meta.capabilities;

  /// What the demo's voice service hears in any recording.
  static const demoTranscript = 'Run the tests here and tell me what fails';

  @override
  Future<void> decide(String approvalId, {required bool allow, bool stepUp = false}) async =>
      _refusals(() => box.decide(approvalId, allow: allow));

  @override
  Future<void> answer(String questionId, String text) async => _refusals(() => box.answer(questionId, text: text));

  @override
  Future<String?> sendGoal(String text, {String? agentHint}) async =>
      _refusals(() => box.sendGoal(text, targetAgentId: agentHint).goalId);

  @override
  Future<void> stop() async => _refusals(box.stop);

  @override
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false}) async =>
      _refusals(() => box.send(agentId, input: input, text: text));

  @override
  Future<void> requestSummary(String agentId) async => _refusals(() => box.requestSummary(agentId));

  @override
  Future<void> holdSize(String agentId, int cols, int rows) async {}

  @override
  Future<void> releaseSize(String agentId) async {}

  @override
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) async {
    final screen = _refusals(() => box.screen(agentId, lines: lines ?? 80));
    return screen.sig == since ? null : screen;
  }

  @override
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint}) async {
    final heard = wav.length > 44 + 16000; // more than half a second of sound
    if (heard) _refusals(() => box.sendVoice(demoTranscript, agentHint: agentHint));
    return VoiceResult(
      serverTime: box.meta.serverTime,
      seq: box.snapshot.headSeq,
      ok: heard,
      state: heard ? VoiceState.sent : VoiceState.nothingHeard,
    );
  }

  @override
  Future<CreateAgentResult> createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
  }) async {
    final agent = _refusals(
      () => box.createAgent(kind: kind, cwd: cwd, title: title, worktreeChoice: worktreeChoice, resume: resume),
    );
    return CreateAgentResult(
      serverTime: box.meta.serverTime,
      seq: box.snapshot.headSeq,
      ok: true,
      agentId: agent.agentId,
    );
  }

  @override
  Future<void> closeAgent(String agentId, {bool? dropPin}) async =>
      _refusals(() => box.closeAgent(agentId, dropPin: dropPin));

  @override
  Future<void> renameAgent(String agentId, String title) async => _refusals(() => box.renameAgent(agentId, title));

  @override
  Future<void> interruptAgent(String agentId) async => _refusals(() => box.interruptAgent(agentId));

  @override
  Future<void> respondDialog(String agentId, String optionId, {required String dialogId, bool stepUp = false}) async =>
      _refusals(() => box.respondDialog(agentId, optionId, dialogId: dialogId));

  @override
  Future<WakeParkedResult> wakeParked(String pinId, {String? worktreeChoice}) async {
    final res = _refusals(() => box.wakeParked(pinId, worktreeChoice: worktreeChoice));
    return WakeParkedResult(
      serverTime: box.meta.serverTime,
      seq: box.snapshot.headSeq,
      ok: true,
      agentId: res.agent.agentId,
      alreadyLive: res.alreadyLive,
    );
  }

  @override
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) async =>
      _refusals(() => box.mergeWorktree(worktreeId, squash: squash, clean: clean));

  @override
  Future<void> resetSysop() async => _refusals(box.resetSysop);

  @override
  Future<void> updateSysopConfig(Autonomy autonomy) async => _refusals(() => box.updateSysopConfig(autonomy));

  @override
  Future<VoiceTranscriptResult> transcribeVoice(Uint8List wav, {String? agentHint}) async {
    final heard = wav.length > 44 + 16000;
    if (!heard) {
      return VoiceTranscriptResult(
        serverTime: box.meta.serverTime,
        seq: box.snapshot.headSeq,
        ok: false,
        text: '',
        confidence: 0,
        state: VoiceTranscribeState.nothingHeard,
      );
    }
    return _refusals(() => box.transcribeVoice(demoTranscript));
  }

  @override
  void sendPresence(PresenceState state, {String? agentId}) {}

  @override
  void ack(Seq seq) {}

  @override
  Stream<ReadSyncedFrame> get readSynced => const Stream.empty();

  @override
  Stream<SysopNotification> get notifications => box.events.expand((e) sync* {
    if (e.data case SysopNotifyEvent(:final notify)) {
      yield SysopNotification(notify: notify, at: e.ts, seq: e.seq);
    }
  });

  @override
  Future<Briefing?> getBriefing({Seq? since}) async =>
      capabilities.contains('briefing') ? _refusals(() => box.briefing(since: since)) : null;

  /// The fake box's refusals as every link reports them.
  static T _refusals<T>(T Function() command) {
    try {
      return command();
    } on FakeBoxRefusal catch (r) {
      throw LinkRefusal(r.error.code, r.error.message);
    }
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    box.close();
  }
}
