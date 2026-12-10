import 'dart:async';
import 'dart:typed_data';

import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'app_harness.dart';

/// The demo box with what a test needs: a link not live, refusals by command, the screen reads counted, the step-ups
/// seen, a box without voice.
class TestLink extends DemoLink {
  TestLink({this.health = LinkHealth.live, this.only, this.stream = false, FakeBox? box})
    : super(box: box ?? FakeBox.design(clock: () => designMoment));

  /// The link's health now.
  LinkHealth health;
  final _healths = StreamController<LinkStatus>.broadcast();
  final _readSynced = StreamController<ReadSyncedFrame>.broadcast();
  final _notifications = StreamController<SysopNotification>.broadcast();

  /// Presence frames emitted via [sendPresence]: `(state, agentId)`.
  final List<(PresenceState, String?)> presences = [];

  /// Ack frames emitted via [ack].
  final List<Seq> acks = [];

  /// Optional scripted briefing override for tests.
  Briefing? briefingOverride;

  /// How many times [getBriefing] was called.
  int briefingCalls = 0;

  /// Emits a `read.synced` control frame as if received over the WebSocket.
  void emitReadSynced(ReadSyncedFrame frame) => _readSynced.add(frame);

  /// Emits a `sysop.notify` event as if received over the WebSocket.
  void emitNotify(SysopNotify notify, {DateTime? at, Seq? seq}) {
    _notifications.add(
      SysopNotification(
        notify: notify,
        at: at ?? designMoment,
        seq: seq ?? Seq(box.snapshot.headSeq.epoch, box.snapshot.headSeq.n + 1),
      ),
    );
  }

  /// How many times the link was asked to try again now ([wake]).
  int wakes = 0;

  @override
  void wake() => wakes++;

  @override
  void sendPresence(PresenceState state, {String? agentId}) => presences.add((state, agentId));

  @override
  void ack(Seq seq) => acks.add(seq);

  @override
  Stream<ReadSyncedFrame> get readSynced => _readSynced.stream;

  @override
  Stream<SysopNotification> get notifications => _notifications.stream;

  @override
  Future<Briefing?> getBriefing({Seq? since}) async {
    briefingCalls++;
    if (!capabilities.contains('briefing')) return null;
    if (briefingOverride != null) return briefingOverride;
    return super.getBriefing(since: since);
  }

  /// The link becomes [health], as a live one would say it.
  void setHealth(LinkHealth health) {
    this.health = health;
    _healths.add(status);
  }

  @override
  Stream<LinkStatus> get statusChanges => _healths.stream;

  /// The box's capabilities instead of the demo's.
  final Set<String>? only;

  /// Whether the box streams its terminals (1.13, `terminal.stream`). Off unless asked: most tests read the polled
  /// screen, which stays the fallback.
  final bool stream;

  /// The next command of this name is refused with this code.
  final Map<String, String> refuse = {};

  /// The step-up each decide and send carried.
  final List<bool> stepUps = [];

  /// What each send typed into a tab: (tab, input or run, text).
  final List<(String, bool, String)> sends = [];

  /// While set, a command run in a tab (not keys) waits for it: the box still confirming it.
  Future<void>? runGate;

  /// How many times the screen was read.
  int screenReads = 0;

  @override
  LinkStatus get status => LinkStatus(health, since: designMoment, lastLive: designMoment);

  @override
  Set<String> get capabilities {
    final all = only ?? super.capabilities;
    return stream ? all : all.difference(FakeBox.streamOf113);
  }

  void _maybe(String command) {
    final code = refuse.remove(command);
    if (code != null) throw LinkRefusal(code, 'refused on purpose');
  }

  /// Goals sent to the sysop: (text, agentHint).
  final List<(String, String?)> goals = [];

  /// Deterministic calls recorded by this test link.
  final List<String> createdKinds = [];
  final List<String> wokenPins = [];
  final List<String> mergedWorktrees = [];
  final List<(String, String, String, bool)> dialogResponses = [];
  int resetCount = 0;
  int voiceSendCalls = 0;
  int voiceTranscribeCalls = 0;

  /// Optional scripted merge result (e.g. to simulate a conflict).
  MergeWorktreeResult? mergeResultOverride;

  /// Optional scripted voice transcript result.
  VoiceTranscriptResult? transcribeResultOverride;

  @override
  Future<String?> sendGoal(String text, {String? agentHint}) async {
    goals.add((text, agentHint));
    _maybe('goal');
    return super.sendGoal(text, agentHint: agentHint);
  }

  @override
  Future<CreateAgentResult> createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
    NewFolderRequest? newFolder,
  }) async {
    createdKinds.add(kind);
    _maybe('createAgent');
    return super.createAgent(
      kind: kind,
      cwd: cwd,
      title: title,
      worktreeChoice: worktreeChoice,
      resume: resume,
      newFolder: newFolder,
    );
  }

  @override
  Future<WakeParkedResult> wakeParked(String pinId, {String? worktreeChoice}) async {
    wokenPins.add(pinId);
    _maybe('wakeParked');
    return super.wakeParked(pinId, worktreeChoice: worktreeChoice);
  }

  @override
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) async {
    mergedWorktrees.add(worktreeId);
    _maybe('mergeWorktree');
    if (mergeResultOverride != null) return mergeResultOverride!;
    return super.mergeWorktree(worktreeId, squash: squash, clean: clean);
  }

  @override
  Future<void> respondDialog(String agentId, String optionId, {required String dialogId, bool stepUp = false}) async {
    dialogResponses.add((agentId, optionId, dialogId, stepUp));
    stepUps.add(stepUp);
    _maybe('respondDialog');
    return super.respondDialog(agentId, optionId, dialogId: dialogId, stepUp: stepUp);
  }

  @override
  Future<void> resetSysop() async {
    resetCount++;
    _maybe('resetSysop');
    return super.resetSysop();
  }

  @override
  Future<void> stop() async {
    _maybe('stop');
    return super.stop();
  }

  @override
  Future<void> decide(String approvalId, {required bool allow, bool stepUp = false}) async {
    stepUps.add(stepUp);
    _maybe('decide');
    return super.decide(approvalId, allow: allow, stepUp: stepUp);
  }

  @override
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false}) async {
    stepUps.add(stepUp);
    sends.add((agentId, input, text));
    if (!input) await runGate;
    _maybe('send');
    return super.send(agentId, input: input, text: text, stepUp: stepUp);
  }

  /// The sizes the full-screen terminal asked for, and the releases (`null`), in order.
  final List<(String, int, int)?> sizes = [];

  @override
  Future<void> holdSize(String agentId, int cols, int rows) async {
    sizes.add((agentId, cols, rows));
    await super.holdSize(agentId, cols, rows);
  }

  @override
  Future<void> releaseSize(String agentId) async {
    sizes.add(null);
    await super.releaseSize(agentId);
  }

  /// While set, the screen has these lines and styles (the box's colours, 1.5), not the demo's.
  (List<String>, List<List<ScreenRun>>?)? screenAs;

  @override
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) async {
    screenReads++;
    final screen = await super.screen(agentId, lines: lines, since: since);
    final as = screenAs;
    return as == null ? screen : screen?.copyWith(lines: as.$1, styles: as.$2, sig: 'c0102030405060708');
  }

  @override
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint}) async {
    voiceSendCalls++;
    _maybe('voice');
    final answer = voiceAnswer;
    if (answer != null) {
      return VoiceResult(serverTime: designMoment, seq: box.snapshot.headSeq, ok: false, state: answer);
    }
    return super.sendVoice(wav, agentHint: agentHint);
  }

  @override
  Future<VoiceTranscriptResult> transcribeVoice(Uint8List wav, {String? agentHint}) async {
    voiceTranscribeCalls++;
    _maybe('transcribe');
    if (transcribeResultOverride != null) return transcribeResultOverride!;
    return super.transcribeVoice(wav, agentHint: agentHint);
  }

  /// What the voice service answers instead of the demo's (null: the demo's).
  VoiceState? voiceAnswer;

  @override
  Future<void> close() async {
    await _healths.close();
    await _readSynced.close();
    await _notifications.close();
    await super.close();
  }
}
