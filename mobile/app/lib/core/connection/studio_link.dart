import 'dart:async';
import 'dart:typed_data';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_link.dart';
import 'link_status.dart';

/// A real box read through its Web Studio, before `/m/v1` (plan D-l): its state, live, and no command. Allow,
/// answers and goals are refused (`read_only`) until the paired link of wave 3, which acts with the device's key.
class StudioLink implements BoxLink {
  StudioLink(Uri events, {required this.name, DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc()),
      _feed = StudioFeed(events, clock: clock) {
    _status = LinkStatus(LinkHealth.connecting, since: _clock());
    _connected = _feed.connected.listen((up) {
      final now = _clock();
      final wasLive = _status.health == LinkHealth.live;
      _status = LinkStatus(
        up ? LinkHealth.live : (_status.lastLive == null ? LinkHealth.connecting : LinkHealth.degraded),
        since: now,
        lastLive: up || wasLive ? now : _status.lastLive,
      );
      _statuses.add(_status);
    });
    _feed.start();
  }

  late LinkStatus _status;
  late final StreamSubscription<bool> _connected;
  final _statuses = StreamController<LinkStatus>.broadcast();

  @override
  LinkStatus get status => _status;

  @override
  Stream<LinkStatus> get statusChanges => _statuses.stream;

  @override
  void wake() {}

  @override
  Future<void> retry() async {}

  /// What the screens call the box.
  final String name;
  final StudioFeed _feed;
  final DateTime Function() _clock;

  @override
  LinkKind get kind => LinkKind.studio;

  @override
  Snapshot? get snapshot => _feed.latest;

  @override
  Stream<Snapshot> get changes => _feed.snapshots;

  /// The Studio's view has no meta of its own: what it serves (nothing beyond the state) is known from the start.
  @override
  bool get metaKnown => true;

  @override
  BoxMeta get meta {
    final head = _feed.latest?.headSeq ?? const Seq('studio', 0);
    return BoxMeta(
      serverTime: _clock(),
      seq: head,
      apiVersion: '1.0',
      boxVersion: 'studio',
      boxId: 'studio',
      name: name,
      epoch: head.epoch,
      headSeq: head,
      minAppVersion: '0.0.0',
    );
  }

  static Never _readOnly() => throw const LinkRefusal('read_only', 'the Studio bridge only reads the box');

  @override
  Set<String> get capabilities => const {};

  @override
  Future<void> decide(String approvalId, {required bool allow, bool stepUp = false}) async => _readOnly();

  @override
  Future<void> answer(String questionId, String text) async => _readOnly();

  @override
  Future<String?> sendGoal(String text, {String? agentHint}) async => _readOnly();

  @override
  Future<void> stop() async => _readOnly();

  @override
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false}) async =>
      _readOnly();

  @override
  Future<void> requestSummary(String agentId) async => _readOnly();

  @override
  Future<void> holdSize(String agentId, int cols, int rows) async {}

  @override
  Future<void> releaseSize(String agentId) async {}

  @override
  Stream<TerminalSignal>? terminal(String agentId) => null;

  @override
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) async => _readOnly();

  @override
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint}) async => _readOnly();

  @override
  Future<CreateAgentResult> createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
    NewFolderRequest? newFolder,
  }) async => _readOnly();

  @override
  Future<void> closeAgent(String agentId, {bool? dropPin, bool? park}) async => _readOnly();

  @override
  Future<void> renameAgent(String agentId, String title) async => _readOnly();

  @override
  Future<void> interruptAgent(String agentId) async => _readOnly();

  @override
  Future<void> respondDialog(String agentId, String optionId, {required String dialogId, bool stepUp = false}) async =>
      _readOnly();

  @override
  Future<WakeParkedResult> wakeParked(String pinId, {String? worktreeChoice}) async => _readOnly();

  @override
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) async => _readOnly();

  @override
  Future<void> resetSysop() async => _readOnly();

  @override
  Future<void> updateSysopConfig(Autonomy autonomy) async => _readOnly();

  @override
  Future<void> updateSysopSettings(UpdateSysopConfigRequest request) async => _readOnly();

  @override
  Future<VoiceTranscriptResult> transcribeVoice(Uint8List wav, {String? agentHint}) async => _readOnly();

  @override
  void sendPresence(PresenceState state, {String? agentId}) {}

  @override
  void ack(Seq seq) {}

  @override
  Stream<ReadSyncedFrame> get readSynced => const Stream.empty();

  @override
  Stream<SysopNotification> get notifications => const Stream.empty();

  @override
  Stream<BoxTheme> get boxThemes => const Stream.empty();

  @override
  Stream<AgentPulseFrame> get pulses => const Stream.empty();

  @override
  Future<Briefing?> getBriefing({Seq? since}) async => null;

  // The Studio bridge reads only the state socket: none of 1.9's reads, and no commands.
  static Never _unsupported() => throw const LinkRefusal('unsupported', 'the Studio bridge reads only the state');

  @override
  Future<FileStat> fileStat(String path, {String? cwd}) async => _unsupported();

  @override
  Future<FileList> fileList(String path) async => _unsupported();

  @override
  Future<FileText> fileRead(String path, {int? max}) async => _unsupported();

  @override
  Future<FileBytes> fileRaw(String path) async => _unsupported();

  @override
  Future<PreviewList> previews() async => _unsupported();

  @override
  Future<UsageReport> usage({UsagePeriod period = UsagePeriod.week}) async => _unsupported();

  @override
  Future<WorktreeDetail> worktreeDetail(String worktreeId) async => _unsupported();

  @override
  Future<WorktreeDiff> worktreeDiff(String worktreeId, {String? file}) async => _unsupported();

  @override
  Future<PushStarted> pushWorktree(String worktreeId) async => _readOnly();

  @override
  Future<SyncWorktreeResult> syncWorktree(String worktreeId, {bool rebase = false}) async => _readOnly();

  @override
  Future<void> removeWorktree(String worktreeId, {bool force = false}) async => _readOnly();

  @override
  Future<PreviewShareResult> sharePreview(int port) async => _readOnly();

  @override
  Future<PreviewRemoveResult> removePreview(int port, {bool confirm = false}) async => _readOnly();

  @override
  Future<PreviewRemoveResult> prunePreviews() async => _readOnly();

  @override
  Future<BoxSettings> boxSettings() async => _unsupported();

  @override
  Future<BoxSettings> updateBoxSettings(UpdateBoxSettingsRequest request) async => _readOnly();

  @override
  Future<void> renameParked(String pinId, String title) async => _readOnly();

  @override
  Future<void> forgetParked(String pinId) async => _readOnly();

  @override
  Future<WorktreeAgentResult> commitWorktree(
    String worktreeId, {
    bool thenMerge = false,
    bool? squash,
    bool? clean,
  }) async => _readOnly();

  @override
  Future<WorktreeAgentResult> resolveWorktree(String worktreeId) async => _readOnly();

  @override
  Future<WorktreeAgentResult> cancelQueuedMerge(String worktreeId) async => _readOnly();

  @override
  Future<PushJob?> repoMainAction(String repoId, RepoMainAction action) async => _readOnly();

  @override
  Future<MergeAllResult> mergeAllWorktrees(String repoId, {bool? squash, bool? clean}) async => _readOnly();

  @override
  Future<RepoContextDetail> repoContext(String repoId) async => _unsupported();

  @override
  Future<void> rewriteRepoContext(String repoId) async => _readOnly();

  @override
  Future<void> close() async {
    await _connected.cancel();
    await _statuses.close();
    await _feed.close();
  }
}
