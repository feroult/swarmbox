import 'dart:async';
import 'dart:typed_data';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../app_version.dart' as app;
import 'box_link.dart';
import 'link_status.dart';

/// Opens the events socket of a box (a test gives a fake one).
typedef EventSocketFactory = EventSocket Function(Uri base, HeadersProvider headers);

/// A paired box through `/m/v1`: it logs in with the device key, loads `GET /snapshot`, then follows
/// `WS /m/v1/events/ws` from its head, applying each event (`snapshot.apply`, as the fake box does). A `reset` reloads the
/// snapshot, tried again with [Backoff] until it comes (degraded meanwhile), and only then resumes the socket; each time
/// the socket goes down, the meta and the snapshot are read again, which logs in again when the token ended and learns
/// that the device was unpaired (then it stops and calls [onRevoked]). The meta is read again on a new epoch and after
/// every drop, so what the box can do follows a restart. The token is renewed before it ends, and the socket moves to
/// the new one without leaving live; a 4401 close logs in before the next try.
///
/// Its [status] is 02's state machine: connecting → live ⇄ degraded; needsLogin (a login page in front of the box) and
/// incompatible (another major of the API, or a box that asks for a newer app) stop it until [retry]. Its commands are
/// signed with the device key by the session (m-v1 1.3) and never sent twice on their own; a refusal is a [LinkRefusal]
/// with the box's code.
class PairedLink implements BoxLink {
  PairedLink(
    Pairing pairing, {
    BoxSession? session,
    EventSocketFactory? socket,
    this.gate,
    this.onRevoked,
    this.appVersion = app.appVersion,
    this.firstRetry = const Duration(seconds: 1),
    DateTime Function()? clock,
  }) : _session = session ?? BoxSession(pairing, gate: gate?.headers),
       _pairing = pairing,
       _newSocket = socket ?? ((base, headers) => EventSocket(base, headers: headers)),
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _backoff = Backoff(base: firstRetry) {
    _status = LinkStatus(LinkHealth.connecting, since: _clock());
    _renewals = _session.renewed.listen((_) => _socket?.reconnect());
    unawaited(_start());
  }

  final Pairing _pairing;
  final BoxSession _session;
  final EventSocketFactory _newSocket;
  final DateTime Function() _clock;
  final void Function()? onRevoked;

  /// The Cloudflare Access in front of the box (plan D-m), when the app is its client: its token rides on every call and
  /// the socket.
  final AccessGate? gate;

  AccessRequired? _accessRequired;

  /// Access answered that it wants a sign-in (the box is behind it, and the app has no client of it yet).
  AccessRequired? get accessRequired => _accessRequired;

  /// Whether "sign-in needed" can be solved in the browser by the app (Managed OAuth), rather than by the person
  /// elsewhere.
  bool get canSignIn => gate != null || _accessRequired != null;

  /// This app's version, against the box's `min_app_version`.
  final String appVersion;

  /// The first wait before reading the box again (while it never answered, or after a reset); then [Backoff]'s.
  final Duration firstRetry;
  final Backoff _backoff;

  EventSocket? _socket;
  StreamSubscription<SocketSignal>? _signals;
  final _changes = StreamController<Snapshot>.broadcast();
  final _statuses = StreamController<LinkStatus>.broadcast();
  final _readSynced = StreamController<ReadSyncedFrame>.broadcast();
  final _notifications = StreamController<SysopNotification>.broadcast();
  final _boxThemes = StreamController<BoxTheme>.broadcast();
  final _pulses = StreamController<AgentPulseFrame>.broadcast();
  late LinkStatus _status;
  BoxMeta? _meta;
  Snapshot? _latest;
  PresenceState _presenceState = PresenceState.foreground;
  String? _presenceAgentId;
  var _closed = false;
  var _run = 0; // a new run after retry(): the old one's late answers are ignored
  Future<bool>? _reading;
  Timer? _again;
  StreamSubscription<void>? _renewals;
  var _attempt = 0; // reads failed in a row, for the backoff
  Duration? _retryAfter; // what the box's last 429 asked for
  LinkProblem? _lastProblem; // the last read's failure, noted even while live
  var _metaStale = false; // read the meta again at the next read (a drop, a new epoch)
  var _resetPending = false; // a reset is waiting for its snapshot before the socket resumes

  @override
  LinkKind get kind => LinkKind.box;

  @override
  Snapshot? get snapshot => _latest;

  @override
  Stream<Snapshot> get changes => _changes.stream;

  @override
  LinkStatus get status => _status;

  @override
  Stream<LinkStatus> get statusChanges => _statuses.stream;

  /// Whether the events socket is open now (the box is followed live).
  bool get live => _socket?.isOpen ?? false;

  @override
  bool get metaKnown => _meta != null;

  @override
  BoxMeta get meta {
    final known = _meta;
    if (known != null) return known;
    final head = _latest?.headSeq ?? const Seq('box', 0);
    return BoxMeta(
      serverTime: _clock(),
      seq: head,
      apiVersion: protocolVersion,
      boxVersion: '',
      boxId: _pairing.boxId,
      name: _pairing.name,
      epoch: head.epoch,
      headSeq: head,
      minAppVersion: '0.0.0',
    );
  }

  /// Where the box is: what the diagnostics show.
  Uri get base => _pairing.base;

  /// This phone's id for the box.
  String get deviceId => _pairing.deviceId;

  void _set(LinkHealth health, {LinkProblem? problem, Duration? retryIn}) {
    if (_closed) return;
    final now = _clock();
    final wasLive = _status.health == LinkHealth.live;
    final lastLive = health == LinkHealth.live || wasLive ? now : _status.lastLive;
    final next = LinkStatus(
      health,
      since: health == _status.health ? _status.since : now,
      lastLive: lastLive,
      problem: health == LinkHealth.live ? null : (problem ?? _status.problem),
      retryIn: retryIn,
    );
    if (next == _status) return;
    _status = next;
    _statuses.add(next);
  }

  Future<void> _start() async {
    final run = _run;
    final socket = _socket = _newSocket(_pairing.base, _headers);
    _signals = socket.signals.listen((s) => _onSignal(run, s));
    await _firstRead(run);
  }

  /// Reads the box until it answers (with [Backoff], or the box's `Retry-After`), then opens the socket from the
  /// snapshot's head.
  Future<void> _firstRead(int run) async {
    bool stopped() => run != _run || _closed || _status.halted;
    if (stopped()) return;
    if (await _read(run) && !stopped()) {
      _attempt = 0;
      _socket!.start(_latest!.headSeq);
      return;
    }
    if (!stopped()) _again = Timer(_nextWait(), () => unawaited(_firstRead(run)));
  }

  /// The wait before the next read: the backoff's, or longer when the box asked for it.
  Duration _nextWait() {
    final backoff = _backoff.delay(_attempt++);
    final asked = _retryAfter;
    _retryAfter = null;
    return asked != null && asked > backoff ? asked : backoff;
  }

  /// The socket's headers. With no token (the box closed the socket with 4401), a login first: never a try with the
  /// token that ended.
  Future<Map<String, String>> _headers() async {
    if (_session.token == null) await _session.login();
    return {...?await gate?.headers(), if (_session.token != null) 'Authorization': 'Bearer ${_session.token}'};
  }

  void _onSignal(int run, SocketSignal signal) {
    if (_closed || run != _run) return;
    switch (signal) {
      case SocketConnected():
        _set(LinkHealth.live);
        _socket?.presence(_presenceState, agentId: _presenceAgentId);
        if (_metaStale) unawaited(_refreshMeta(run));
      case SocketEvent(:final event):
        if (event.data case SysopNotifyEvent(:final notify)) {
          _notifications.add(SysopNotification(notify: notify, at: event.ts, seq: event.seq));
        }
        if (event.data case BoxThemeEvent(:final changed)) {
          _meta = _meta?.copyWith(theme: changed.theme); // meta says the family the box shows now
          _boxThemes.add(changed.theme);
        }
        final now = _latest;
        if (now == null) return;
        try {
          _publish(now.apply(event));
        } on EpochMismatch {
          _metaStale = true;
          unawaited(_reload(run));
        }
      case SocketReadSynced(:final synced):
        _readSynced.add(synced);
      case SocketPulse(:final pulse):
        _pulses.add(pulse);
      case SocketReset(:final reason):
        _resetPending = true;
        if (reason == ResetReason.newEpoch) _metaStale = true; // a restarted box: its version and capabilities too
        unawaited(_reload(run));
      case SocketDown(:final cause, :final retryIn, :final closeCode):
        if (closeCode == 4401) _session.forgetToken(); // the token ended: the next try logs in first
        _metaStale = true;
        final everLive = _status.lastLive != null;
        _set(everLive ? LinkHealth.degraded : LinkHealth.connecting, problem: _unreachable(cause), retryIn: retryIn);
        unawaited(_read(run)); // a fresh state, a new token, or the news that the device was unpaired
    }
  }

  /// After a reset: the snapshot again, then the socket from its head. A read that fails is tried again with
  /// [Backoff] (degraded meanwhile, so never "live" with no events), until one comes or the link stops.
  Future<void> _reload(int run) async {
    _again?.cancel();
    bool stopped() => _closed || run != _run || _status.halted;
    if (await _read(run)) {
      if (stopped()) return;
      _attempt = 0;
      _resetPending = false;
      _socket?.resume(_latest!.headSeq);
      return;
    }
    if (stopped()) return;
    final wait = _nextWait();
    _set(_status.lastLive != null ? LinkHealth.degraded : LinkHealth.connecting, problem: _lastProblem, retryIn: wait);
    _again = Timer(wait, () => unawaited(_reload(run)));
  }

  /// The meta alone, again (the socket is back after a drop that no read followed): capabilities, `box_version` and
  /// `min_app_version` of the box as it is now. A failure leaves it for the next drop.
  Future<void> _refreshMeta(int run) async {
    try {
      final meta = await _session.api.meta();
      if (_closed || run != _run) return;
      _meta = meta;
      _metaStale = false;
      final why = _incompatibility(meta);
      if (why != null) _halt(LinkHealth.incompatible, why);
    } on Object {
      return;
    }
  }

  /// Reads the meta (again when stale) and the snapshot; true when it has one. One read at a time.
  Future<bool> _read(int run) => _reading ??= () async {
    try {
      final meta = _metaStale || _meta == null ? await _session.api.meta() : _meta!;
      _meta = meta;
      _metaStale = false;
      final why = _incompatibility(meta);
      if (why != null) {
        _halt(LinkHealth.incompatible, why);
        return false;
      }
      final next = await _session.snapshot();
      if (_closed || run != _run) return false;
      _publish(next);
      return true;
    } on BoxApiException catch (e) {
      // A 401 with the box's own body (`bad_challenge`, a login that crossed another) is the box's: logged in again
      // at the next try, with backoff. Only Access or a login page in front of the box stops the link (below).
      if (e.error.code == 'device_revoked') {
        _revoked();
      } else {
        _retryAfter = e.retryAfter;
        _note(LinkProblem(LinkProblemKind.boxSaid, detail: '${e.status} ${e.error.code}: ${e.error.message}'));
      }
      return false;
    } on AccessSignInNeeded catch (e) {
      _halt(LinkHealth.needsLogin, LinkProblem(LinkProblemKind.signInAgain, detail: e.reason));
      return false;
    } on AccessRequired catch (e) {
      _accessRequired = e;
      if (gate == null) {
        _halt(LinkHealth.needsLogin, const LinkProblem(LinkProblemKind.accessRequired));
      } else {
        gate!.dropAccessToken(); // refused before its end: the next read refreshes it
        _note(const LinkProblem(LinkProblemKind.accessRefused));
      }
      return false;
    } on BoxProtocolError catch (e) {
      final problem = LinkProblem(LinkProblemKind.unexpected, detail: e.message);
      if (e.isLoginWall) {
        _halt(LinkHealth.needsLogin, problem);
      } else {
        _note(problem);
      }
      return false;
    } on BoxUnreachable catch (e) {
      _note(_unreachable(e.cause));
      return false;
    } on BoxNoAnswer catch (e) {
      _note(LinkProblem(LinkProblemKind.noAnswer, detail: '${e.cause}'));
      return false;
    } finally {
      _reading = null;
    }
  }();

  /// Why this app cannot follow the box, or null.
  LinkProblem? _incompatibility(BoxMeta meta) {
    final major = meta.apiVersion.split('.').first;
    if (major != protocolVersion.split('.').first) return LinkProblem(LinkProblemKind.otherApi, boxApi: major);
    if (!app.atLeastVersion(appVersion, meta.minAppVersion)) {
      return LinkProblem(LinkProblemKind.appTooOld, minApp: meta.minAppVersion, thisApp: appVersion);
    }
    return null;
  }

  /// A problem while connecting or degraded, noted without changing the state (kept for a reload that fails while
  /// the status still says live).
  void _note(LinkProblem problem) {
    _lastProblem = problem;
    if (_status.health == LinkHealth.live) return;
    _set(_status.health, problem: problem, retryIn: _status.retryIn);
  }

  void _halt(LinkHealth health, LinkProblem problem) {
    _again?.cancel();
    final socket = _socket;
    _socket = null;
    unawaited(_signals?.cancel());
    if (socket != null) unawaited(socket.close());
    _set(health, problem: problem);
  }

  static LinkProblem _unreachable(Object? cause) => cause == null
      ? const LinkProblem(LinkProblemKind.socketClosed)
      : LinkProblem(LinkProblemKind.unreachable, detail: '$cause');

  void _publish(Snapshot next) {
    if (_closed) return;
    _latest = next;
    _changes.add(next);
  }

  void _revoked() {
    if (_closed) return;
    unawaited(close());
    onRevoked?.call();
  }

  @override
  void wake() {
    if (_closed || _status.halted) return;
    if (_status.health == LinkHealth.live) return;
    if (_resetPending) {
      // A reset waits for its snapshot: read it now, not at the backoff's next try.
      _attempt = 0;
      unawaited(_reload(_run));
      return;
    }
    final socket = _socket;
    if (socket != null && socket.lastSeq != null) {
      socket.retryNow();
    } else {
      _again?.cancel();
      unawaited(_firstRead(_run));
    }
  }

  @override
  Future<void> retry() async {
    if (_closed || !_status.halted) return;
    _run += 1;
    _meta = null;
    _attempt = 0;
    _resetPending = false;
    _set(LinkHealth.connecting, problem: _status.problem);
    await _start();
  }

  @override
  Set<String> get capabilities => meta.capabilities;

  @override
  Future<void> decide(String approvalId, {required bool allow, bool stepUp = false}) =>
      _command(() => _session.decide(approvalId, allow: allow, stepUp: stepUp));

  @override
  Future<void> answer(String questionId, String text) => _command(() => _session.answer(questionId, text));

  @override
  Future<String?> sendGoal(String text, {String? agentHint}) =>
      _command(() => _session.sendGoal(text, agentHint: agentHint)).then((ack) => ack.goalId);

  @override
  Future<void> stop() => _command(_session.stop);

  @override
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false}) =>
      _command(() => _session.send(agentId, input ? SendMode.input : SendMode.run, text, stepUp: stepUp));

  @override
  Future<void> requestSummary(String agentId) => _command(() => _session.requestSummary(agentId));

  @override
  Future<void> holdSize(String agentId, int cols, int rows) async {
    if (capabilities.contains('terminal.size')) await _command(() => _session.holdSize(agentId, cols, rows));
  }

  @override
  Future<void> releaseSize(String agentId) async {
    if (capabilities.contains('terminal.size')) await _command(() => _session.releaseSize(agentId));
  }

  @override
  Stream<TerminalSignal>? terminal(String agentId) {
    if (!capabilities.contains('terminal.stream')) return null;
    TerminalSocket? socket;
    StreamSubscription<TerminalSignal>? signals;
    late final StreamController<TerminalSignal> out;
    out = StreamController<TerminalSignal>(
      onListen: () {
        final s = socket = TerminalSocket(_pairing.base, agentId, headers: _headers);
        signals = s.signals.listen(out.add);
        s.start();
      },
      onCancel: () async {
        await signals?.cancel();
        await socket?.close();
        await out.close();
      },
    );
    return out.stream;
  }

  @override
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) =>
      _command(() => _session.screen(agentId, lines: lines, since: since));

  @override
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint}) =>
      _command(() => _session.sendVoice(wav, agentHint: agentHint));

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
    return _command(
      () => _session.createAgent(
        kind: kind,
        cwd: cwd,
        title: title,
        worktreeChoice: worktreeChoice,
        resume: resume,
        newFolder: newFolder,
      ),
    );
  }

  @override
  Future<void> closeAgent(String agentId, {bool? dropPin, bool? park}) async {
    if (park != null) requireCapability(this, BoxCapability.agentsPark);
    await _command(() => _session.closeAgent(agentId, dropPin: dropPin, park: park));
  }

  @override
  Future<void> renameAgent(String agentId, String title) => _command(() => _session.renameAgent(agentId, title));

  @override
  Future<void> interruptAgent(String agentId) => _command(() => _session.interruptAgent(agentId));

  @override
  Future<void> respondDialog(String agentId, String optionId, {required String dialogId, bool stepUp = false}) =>
      _command(() => _session.respondDialog(agentId, optionId, dialogId: dialogId, stepUp: stepUp));

  @override
  Future<WakeParkedResult> wakeParked(String pinId, {String? worktreeChoice}) =>
      _command(() => _session.wakeParked(pinId, worktreeChoice: worktreeChoice));

  @override
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) =>
      _command(() => _session.mergeWorktree(worktreeId, squash: squash, clean: clean));

  @override
  Future<void> resetSysop() => _command(_session.resetSysop);

  @override
  Future<void> updateSysopConfig(Autonomy autonomy) => _command(() => _session.updateSysopConfig(autonomy));

  /// Once the box takes them, the meta this link keeps says the new settings (the box sends no event for them).
  @override
  Future<void> updateSysopSettings(UpdateSysopConfigRequest request) async {
    await _command(() => _session.updateSysopSettings(request));
    final s = _meta?.sysop;
    if (s == null) return;
    _meta = _meta!.copyWith(
      sysop: s.copyWith(
        autonomy: request.autonomy ?? s.autonomy,
        brain: request.brain ?? s.brain,
        model: request.model ?? s.model,
        countdown: request.countdown ?? s.countdown,
        autoname: request.autoname ?? s.autoname,
        autocontext: request.autocontext ?? s.autocontext,
        summaries: request.summaries ?? s.summaries,
      ),
    );
  }

  @override
  Future<VoiceTranscriptResult> transcribeVoice(Uint8List wav, {String? agentHint}) =>
      _command(() => _session.transcribeVoice(wav, agentHint: agentHint));

  @override
  void sendPresence(PresenceState state, {String? agentId}) {
    _presenceState = state;
    _presenceAgentId = state == PresenceState.foreground ? agentId : null;
    if (_closed) return;
    final socket = _socket;
    if (socket != null && socket.isOpen) {
      socket.presence(_presenceState, agentId: _presenceAgentId);
    }
  }

  @override
  void ack(Seq seq) {
    if (_closed) return;
    final socket = _socket;
    if (socket != null && socket.isOpen) {
      socket.ack(seq);
    }
  }

  @override
  Stream<ReadSyncedFrame> get readSynced => _readSynced.stream;

  @override
  Stream<SysopNotification> get notifications => _notifications.stream;

  @override
  Stream<BoxTheme> get boxThemes => _boxThemes.stream;

  @override
  Stream<AgentPulseFrame> get pulses => _pulses.stream;

  @override
  Future<Briefing?> getBriefing({Seq? since}) async {
    if (!capabilities.contains('briefing')) return null;
    return _command(() => _session.getBriefing(since: since));
  }

  // ---- 1.9 (04 §4.7) ----

  @override
  Future<FileStat> fileStat(String path, {String? cwd}) =>
      _needs(BoxCapability.files, () => _session.fileStat(path, cwd: cwd));

  @override
  Future<FileList> fileList(String path) => _needs(BoxCapability.files, () => _session.fileList(path));

  @override
  Future<FileText> fileRead(String path, {int? max}) =>
      _needs(BoxCapability.files, () => _session.fileRead(path, max: max));

  @override
  Future<FileBytes> fileRaw(String path) => _needs(BoxCapability.files, () => _session.fileRaw(path));

  @override
  Future<PreviewList> previews() => _needs(BoxCapability.previews, _session.previews);

  @override
  Future<UsageReport> usage({UsagePeriod period = UsagePeriod.week}) =>
      _needs(BoxCapability.usage, () => _session.usage(period: period));

  @override
  Future<WorktreeDetail> worktreeDetail(String worktreeId) =>
      _needs(BoxCapability.worktreesDetail, () => _session.worktree(worktreeId));

  @override
  Future<WorktreeDiff> worktreeDiff(String worktreeId, {String? file}) =>
      _needs(BoxCapability.worktreesDetail, () => _session.worktreeDiff(worktreeId, file: file));

  @override
  Future<PushStarted> pushWorktree(String worktreeId) =>
      _needs(BoxCapability.worktreesPush, () => _session.pushWorktree(worktreeId));

  @override
  Future<SyncWorktreeResult> syncWorktree(String worktreeId, {bool rebase = false}) =>
      _needs(BoxCapability.worktreesDetail, () => _session.syncWorktree(worktreeId, rebase: rebase ? true : null));

  @override
  Future<void> removeWorktree(String worktreeId, {bool force = false}) =>
      _needs(BoxCapability.worktreesDetail, () => _session.removeWorktree(worktreeId, force: force ? true : null));

  // ---- 1.10 (04 §4.8) ----

  @override
  Future<PreviewShareResult> sharePreview(int port) =>
      _needs(BoxCapability.previewsManage, () => _session.sharePreview(port));

  @override
  Future<PreviewRemoveResult> removePreview(int port, {bool confirm = false}) =>
      _needs(BoxCapability.previewsManage, () => _session.removePreview(port, confirm: confirm));

  @override
  Future<BoxSettings> boxSettings() => _needs(BoxCapability.boxSettings, _session.boxSettings);

  @override
  Future<BoxSettings> updateBoxSettings(UpdateBoxSettingsRequest request) =>
      _needs(BoxCapability.boxSettings, () => _session.updateBoxSettings(request));

  @override
  Future<PreviewRemoveResult> prunePreviews() => _needs(BoxCapability.previewsManage, _session.prunePreviews);

  @override
  Future<void> renameParked(String pinId, String title) =>
      _needs(BoxCapability.agentsPark, () => _session.renameParked(pinId, title));

  @override
  Future<void> forgetParked(String pinId) => _needs(BoxCapability.agentsPark, () => _session.forgetParked(pinId));

  @override
  Future<WorktreeAgentResult> commitWorktree(String worktreeId, {bool thenMerge = false, bool? squash, bool? clean}) =>
      _needs(
        BoxCapability.worktreesCommit,
        () => _session.commitWorktree(worktreeId, thenMerge: thenMerge, squash: squash, clean: clean),
      );

  @override
  Future<WorktreeAgentResult> resolveWorktree(String worktreeId) =>
      _needs(BoxCapability.worktreesCommit, () => _session.resolveWorktree(worktreeId));

  @override
  Future<WorktreeAgentResult> cancelQueuedMerge(String worktreeId) =>
      _needs(BoxCapability.worktreesCommit, () => _session.cancelQueuedMerge(worktreeId));

  @override
  Future<PushJob?> repoMainAction(String repoId, RepoMainAction action) =>
      _needs(BoxCapability.reposMain, () => _session.repoMainAction(repoId, action));

  @override
  Future<MergeAllResult> mergeAllWorktrees(String repoId, {bool? squash, bool? clean}) =>
      _needs(BoxCapability.reposMain, () => _session.mergeAllWorktrees(repoId, squash: squash, clean: clean));

  @override
  Future<RepoContextDetail> repoContext(String repoId) =>
      _needs(BoxCapability.reposContext, () => _session.repoContext(repoId));

  @override
  Future<void> rewriteRepoContext(String repoId) =>
      _needs(BoxCapability.reposContext, () => _session.rewriteRepoContext(repoId));

  /// The box's administration (1.14, [BoxCapability.boxAdmin]): [call] on this box's session, refused `unsupported`
  /// without the capability; the box's refusals and a lost link as every command reports them. The admin feature's
  /// data layer is its only caller (`BoxAdminSource`).
  Future<T> admin<T>(Future<T> Function(BoxSession session) call) =>
      _needs(BoxCapability.boxAdmin, () => call(_session));

  /// The sysop's activity (1.14, [BoxCapability.sysopActivity]): [call] on this box's session, refused `unsupported`
  /// without the capability; failures as every command reports them. The sysop activity feature's data layer is its
  /// only caller (`BoxActivitySource`).
  Future<T> activity<T>(Future<T> Function(BoxSession session) call) =>
      _needs(BoxCapability.sysopActivity, () => call(_session));

  /// [call] when the box serves [capability], else refused `unsupported`.
  Future<T> _needs<T>(String capability, Future<T> Function() call) async {
    requireCapability(this, capability);
    return _command(call);
  }

  /// A call to the box, its failures as every link reports them. A revoked device stops the link, as a read does.
  Future<T> _command<T>(Future<T> Function() call) async {
    if (_closed) throw const LinkRefusal('closed', 'the link to this box is closed');
    if (_status.halted) throw LinkRefusal('sign_in_needed', '${_status.problem ?? 'the box needs a sign-in'}');
    try {
      return await call();
    } on BoxApiException catch (e) {
      if (e.error.code == 'device_revoked') _revoked();
      throw LinkRefusal(e.error.code, e.error.message);
    } on AccessSignInNeeded catch (e) {
      throw LinkRefusal('sign_in_needed', e.reason);
    } on AccessRequired {
      throw const LinkRefusal('sign_in_needed', 'the box is behind Cloudflare Access: sign in');
    } on BoxProtocolError catch (e) {
      throw LinkRefusal(e.isLoginWall ? 'sign_in_needed' : 'protocol_error', e.message);
    } on BoxUnreachable catch (e) {
      throw LinkRefusal('unreachable', '${_unreachable(e.cause)}');
    } on BoxNoAnswer catch (e) {
      // Sent, and no answer in time: it may have been applied. Never sent again on its own.
      throw LinkRefusal('no_answer', '${e.cause}');
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _again?.cancel();
    await _renewals?.cancel();
    await _signals?.cancel();
    await _socket?.close();
    _session.close();
    gate?.close();
    await _changes.close();
    await _statuses.close();
    await _readSynced.close();
    await _notifications.close();
    await _boxThemes.close();
    await _pulses.close();
  }
}
