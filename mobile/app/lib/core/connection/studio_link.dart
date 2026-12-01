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
  }) async => _readOnly();

  @override
  Future<void> closeAgent(String agentId, {bool? dropPin}) async => _readOnly();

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
  Future<Briefing?> getBriefing({Seq? since}) async => null;

  @override
  Future<void> close() async {
    await _connected.cancel();
    await _statuses.close();
    await _feed.close();
  }
}
