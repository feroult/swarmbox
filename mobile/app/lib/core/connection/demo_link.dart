import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:swarmbox_client/swarmbox_client.dart'
    show FileBytes, TerminalDown, TerminalOpened, TerminalOutput, TerminalReplay, TerminalSignal, terminalTabClosed;
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_link.dart';
import 'link_status.dart';

/// What `?demo=<mode>` shows on the web (mobile plan M23), so every state of home can be seen: the design's box alive,
/// a box with nothing in it, a box that was lost (Retry brings it back), or the app still reading its paired boxes;
/// and the story a store reviewer can follow (M80: a goal, an approval, a merge), which Connect's "Try the demo box"
/// opens.
enum DemoMode {
  live,
  empty,
  offline,
  loading,
  story;

  /// The mode `?demo=<value>` names; the live box for `?demo` alone or a value it does not know.
  static DemoMode of(String? value) => values.where((m) => m.name == value).firstOrNull ?? live;
}

/// The demo mode's box: the design's fake box, kept alive by a [DemoScript] beat (no beat in tests, which drive [box]).
class DemoLink implements BoxLink {
  /// Alive, its box speaks [language] (`pt` or `en`, read as each line is said; English when null), as the story's.
  DemoLink({FakeBox? box, Duration? beat, String Function()? language}) : box = box ?? FakeBox.design(), story = null {
    if (beat != null) {
      final script = _script = DemoScript(this.box, language: language);
      // Lost, the box's last word stays as it was.
      _timer = Timer.periodic(beat, (_) {
        if (_status.health == LinkHealth.live) script.beat();
      });
      // A change of the app's language (and its first one, just after the first frame) is heard at once (M93).
      _voice = Timer.periodic(const Duration(milliseconds: 300), (_) => script.voice());
    }
  }

  /// The demo as a story (`?demo=story`, Connect's "Try the demo box"): [story] plays on each beat (none in tests,
  /// which call its `beat` themselves).
  /// Its box speaks [language] (`pt` or `en`, read as each line is said; English when null).
  factory DemoLink.story({Duration? beat, DateTime Function()? clock, String Function()? language}) {
    final box = DemoStory.newBox(clock: clock);
    return DemoLink._story(box, DemoStory(box, language: language), beat);
  }

  DemoLink._story(this.box, DemoStory script, Duration? beat) : story = script {
    if (beat != null) _timer = Timer.periodic(beat, (_) => script.beat());
  }

  /// The demo box for [mode]: [DemoMode.empty] has no tabs, no worktrees, nothing parked, no previews and no usage;
  /// [DemoMode.offline] starts lost.
  factory DemoLink.mode(DemoMode mode, {Duration? beat, DateTime Function()? clock, String Function()? language}) {
    if (mode == DemoMode.story) return DemoLink.story(beat: beat, clock: clock, language: language);
    final design = FakeBox.design(clock: clock);
    if (mode != DemoMode.empty) {
      return DemoLink(box: design, beat: beat, language: language)..offline = mode == DemoMode.offline;
    }
    final empty = design.snapshot.copyWith(
      agents: const [],
      folders: const [],
      worktrees: const [],
      parked: const [],
      pending: const Pending(),
      activeAgentId: null,
      // A sysop with nothing to watch: idle, no goal of its own.
      sysop: design.snapshot.sysop?.copyWith(state: SysopState.idle, sentence: '', queueLen: 0, goals: const []),
    );
    return DemoLink(
        box: FakeBox(snapshot: empty, meta: design.meta, clock: clock),
        beat: beat,
        language: language,
      )
      ..box.hasPreviews = false
      ..box.hasUsage = false;
  }

  /// The fake box behind the link: tests script it directly.
  final FakeBox box;

  /// The story it plays, in [DemoMode.story]; null in the other modes.
  final DemoStory? story;
  Timer? _timer;

  /// The live demo's script (with a beat), which also says the box's words in the app's language.
  DemoScript? _script;
  Timer? _voice;

  @override
  LinkKind get kind => LinkKind.demo;

  @override
  BoxMeta get meta => box.meta;

  @override
  bool get metaKnown => true;

  /// The demo box is in memory: live, unless [offline] says it was lost.
  late LinkStatus _status = LinkStatus(LinkHealth.live, since: box.meta.serverTime, lastLive: box.meta.serverTime);
  final _statuses = StreamController<LinkStatus>.broadcast();
  Timer? _back;

  @override
  LinkStatus get status => _status;

  @override
  Stream<LinkStatus> get statusChanges => _statuses.stream;

  /// Whether the demo box is lost now (`?demo=offline`): its last state stays, dimmed, until [wake] or [retry].
  bool get offline => _status.health != LinkHealth.live;

  set offline(bool lost) {
    _back?.cancel();
    final now = box.snapshot.serverTime;
    _set(
      lost
          ? LinkStatus(
              LinkHealth.degraded,
              since: now,
              lastLive: now.subtract(const Duration(minutes: 2)),
              problem: const LinkProblem(LinkProblemKind.unreachable),
              retryIn: const Duration(seconds: 8),
            )
          : LinkStatus(LinkHealth.live, since: now, lastLive: now),
    );
  }

  void _set(LinkStatus status) {
    _status = status;
    if (!_statuses.isClosed) _statuses.add(status);
  }

  /// Lost, a try now finds the demo box again after a moment, as a real box would answer.
  @override
  void wake() {
    if (!offline) return;
    _back?.cancel();
    _back = Timer(const Duration(milliseconds: 600), () => offline = false);
  }

  @override
  Future<void> retry() async => wake();

  @override
  Snapshot get snapshot => box.snapshot;

  @override
  Stream<Snapshot> get changes => box.events.map((_) => box.snapshot);

  /// Alive (on a beat, as the app shows it), the demo box also writes a recording down before it sends it
  /// (`voice.transcribe`), as a box with the voice addon does, so Speak can type words straight into a tab (M78); the
  /// tests' still box sends recordings as they are.
  @override
  Set<String> get capabilities =>
      _timer == null ? box.meta.capabilities : {...box.meta.capabilities, 'voice.transcribe'};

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

  /// The sizes the terminal screens hold now (the demo box has no PTY: its live terminal replays at them).
  final _holds = <String, (int, int)>{};
  final _holdChanges = StreamController<String>.broadcast(sync: true);

  @override
  Future<void> holdSize(String agentId, int cols, int rows) async {
    _holds[agentId] = (cols, rows);
    _holdChanges.add(agentId);
  }

  @override
  Future<void> releaseSize(String agentId) async {
    _holds.remove(agentId);
  }

  /// The demo box's live terminal, as the box serves it: quiet until the tab is held, then a replay of its
  /// [DemoTerminal] at the held size, its repaints as the box changes, a resize when the hold changes size.
  @override
  Stream<TerminalSignal>? terminal(String agentId) {
    if (!capabilities.contains('terminal.stream')) return null;
    DemoTerminal? term;
    (int, int)? size;
    StreamSubscription<String>? holds;
    StreamSubscription<BoxEvent>? events;
    late final StreamController<TerminalSignal> out;
    void replay() {
      final held = size = _holds[agentId];
      if (held == null || !box.snapshot.agents.any((a) => a.agentId == agentId)) return;
      final t = term = DemoTerminal(box, agentId);
      out
        ..add(TerminalReplay(held.$1, held.$2))
        ..add(TerminalOutput(utf8.encode(t.replay(cols: held.$1))));
    }

    out = StreamController<TerminalSignal>(
      onListen: () {
        out.add(const TerminalOpened());
        replay();
        holds = _holdChanges.stream.where((id) => id == agentId).listen((_) {
          final now = _holds[agentId];
          // The demo has no emulator of its own to reflow: another size is a new replay at it.
          if (term == null || (now != null && now != size)) replay();
        });
        events = box.events.listen((_) {
          if (!box.snapshot.agents.any((a) => a.agentId == agentId)) {
            out.add(const TerminalDown(null, null, closeCode: terminalTabClosed));
            unawaited(events?.cancel());
            return;
          }
          final bytes = term?.update(cols: size?.$1 ?? 80);
          if (bytes != null) out.add(TerminalOutput(utf8.encode(bytes)));
        });
      },
      onCancel: () async {
        await holds?.cancel();
        await events?.cancel();
        await out.close();
      },
    );
    return out.stream;
  }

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
    NewFolderRequest? newFolder,
  }) async {
    if (newFolder != null) requireCapability(this, BoxCapability.agentsNewFolder);
    final agent = _refusals(
      () => box.createAgent(
        kind: kind,
        cwd: cwd,
        title: title,
        worktreeChoice: worktreeChoice,
        resume: resume,
        newFolder: newFolder,
      ),
    );
    return CreateAgentResult(
      serverTime: box.meta.serverTime,
      seq: box.snapshot.headSeq,
      ok: true,
      agentId: agent.agentId,
    );
  }

  @override
  Future<void> closeAgent(String agentId, {bool? dropPin, bool? park}) async {
    if (park != null) requireCapability(this, BoxCapability.agentsPark);
    _refusals(() => box.closeAgent(agentId, dropPin: dropPin, park: park));
  }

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
  Future<void> updateSysopSettings(UpdateSysopConfigRequest request) async =>
      _refusals(() => box.updateSysopSettings(request));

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
  Stream<AgentPulseFrame> get pulses => box.pulses;

  @override
  Stream<SysopNotification> get notifications => box.events.expand((e) sync* {
    if (e.data case SysopNotifyEvent(:final notify)) {
      yield SysopNotification(notify: notify, at: e.ts, seq: e.seq);
    }
  });

  @override
  Stream<BoxTheme> get boxThemes => box.events.expand((e) sync* {
    if (e.data case BoxThemeEvent(:final changed)) yield changed.theme;
  });

  @override
  Future<Briefing?> getBriefing({Seq? since}) async => capabilities.contains('briefing')
      ? _refusals(() {
          final briefing = box.briefing(since: since);
          return _script?.voiceBriefing(briefing) ?? briefing;
        })
      : null;

  // ---- 1.9 (04 §4.7): the demo box's file tree, previews, a ledger of usage, its worktrees ----

  @override
  Future<FileStat> fileStat(String path, {String? cwd}) async =>
      _needs(BoxCapability.files, () => box.fileStat(path, cwd: cwd));

  @override
  Future<FileList> fileList(String path) async => _needs(BoxCapability.files, () => box.fileList(path));

  @override
  Future<FileText> fileRead(String path, {int? max}) async =>
      _needs(BoxCapability.files, () => box.fileRead(path, max: max));

  @override
  Future<FileBytes> fileRaw(String path) async => _needs(BoxCapability.files, () {
    final raw = box.fileRaw(path);
    return FileBytes(raw.bytes, mime: raw.mime);
  });

  @override
  Future<PreviewList> previews() async => _needs(BoxCapability.previews, box.previews);

  @override
  Future<UsageReport> usage({UsagePeriod period = UsagePeriod.week}) async =>
      _needs(BoxCapability.usage, () => box.usage(period: period));

  @override
  Future<WorktreeDetail> worktreeDetail(String worktreeId) async =>
      _needs(BoxCapability.worktreesDetail, () => box.worktreeDetail(worktreeId));

  @override
  Future<WorktreeDiff> worktreeDiff(String worktreeId, {String? file}) async =>
      _needs(BoxCapability.worktreesDetail, () => box.worktreeDiff(worktreeId, file: file));

  @override
  Future<PushStarted> pushWorktree(String worktreeId) async =>
      _needs(BoxCapability.worktreesPush, () => box.pushWorktree(worktreeId));

  @override
  Future<SyncWorktreeResult> syncWorktree(String worktreeId, {bool rebase = false}) async =>
      _needs(BoxCapability.worktreesDetail, () => box.syncWorktree(worktreeId, rebase: rebase));

  @override
  Future<void> removeWorktree(String worktreeId, {bool force = false}) async =>
      _needs(BoxCapability.worktreesDetail, () => box.removeWorktree(worktreeId, force: force));

  // ---- 1.10 (04 §4.8) ----

  @override
  Future<PreviewShareResult> sharePreview(int port) async =>
      _needs(BoxCapability.previewsManage, () => box.sharePreview(port));

  @override
  Future<PreviewRemoveResult> removePreview(int port, {bool confirm = false}) async =>
      _needs(BoxCapability.previewsManage, () => box.removePreview(port, confirm: confirm));

  @override
  Future<BoxSettings> boxSettings() async => _needs(BoxCapability.boxSettings, box.boxSettings);

  @override
  Future<BoxSettings> updateBoxSettings(UpdateBoxSettingsRequest request) async =>
      _needs(BoxCapability.boxSettings, () => box.updateBoxSettings(request));

  @override
  Future<PreviewRemoveResult> prunePreviews() async => _needs(BoxCapability.previewsManage, box.prunePreviews);

  @override
  Future<void> renameParked(String pinId, String title) async =>
      _needs(BoxCapability.agentsPark, () => box.renameParked(pinId, title));

  @override
  Future<void> forgetParked(String pinId) async => _needs(BoxCapability.agentsPark, () => box.forgetParked(pinId));

  @override
  Future<WorktreeAgentResult> commitWorktree(
    String worktreeId, {
    bool thenMerge = false,
    bool? squash,
    bool? clean,
  }) async => _needs(
    BoxCapability.worktreesCommit,
    () => box.commitWorktree(worktreeId, thenMerge: thenMerge, squash: squash, clean: clean),
  );

  @override
  Future<WorktreeAgentResult> resolveWorktree(String worktreeId) async =>
      _needs(BoxCapability.worktreesCommit, () => box.resolveWorktree(worktreeId));

  @override
  Future<WorktreeAgentResult> cancelQueuedMerge(String worktreeId) async =>
      _needs(BoxCapability.worktreesCommit, () => box.cancelQueuedMerge(worktreeId));

  @override
  Future<PushJob?> repoMainAction(String repoId, RepoMainAction action) async => _needs(
    BoxCapability.reposMain,
    () => box.repoMainAction(repoId, action, confirm: action.destructive ? true : null)?.job,
  );

  @override
  Future<MergeAllResult> mergeAllWorktrees(String repoId, {bool? squash, bool? clean}) async =>
      _needs(BoxCapability.reposMain, () => box.mergeAllWorktrees(repoId, squash: squash, clean: clean));

  /// The sysop's activity (1.14, [BoxCapability.sysopActivity]) as the demo box acts it out: [call] on [box], its
  /// refusals as every link reports them. The sysop activity feature's data layer is its only caller.
  Future<T> activity<T>(T Function(FakeBox box) call) async => _needs(BoxCapability.sysopActivity, () => call(box));

  @override
  Future<RepoContextDetail> repoContext(String repoId) async =>
      _needs(BoxCapability.reposContext, () => box.repoContext(repoId));

  @override
  Future<void> rewriteRepoContext(String repoId) async =>
      _needs(BoxCapability.reposContext, () => box.rewriteRepoContext(repoId));

  /// [read] when the demo box serves [capability] (a test may give it a meta without), else refused `unsupported`.
  T _needs<T>(String capability, T Function() read) {
    requireCapability(this, capability);
    return _refusals(read);
  }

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
    _voice?.cancel();
    _back?.cancel();
    story?.close();
    await _holdChanges.close();
    await _statuses.close();
    box.close();
  }
}
