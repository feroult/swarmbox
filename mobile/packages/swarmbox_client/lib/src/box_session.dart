import 'dart:async';
import 'dart:typed_data';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_api.dart';
import 'command_signer.dart';
import 'device_key.dart';
import 'errors.dart';

/// A paired device's way into its box: what it keeps after pairing.
final class Pairing {
  const Pairing({
    required this.base,
    required this.boxId,
    required this.deviceId,
    required this.key,
    required this.name,
  });

  /// `https://<host>/m/v1`.
  final Uri base;
  final String boxId;
  final String deviceId;
  final DeviceKey key;

  /// What the screens call the box.
  final String name;
}

/// Pairs a device with a box: a new key, sent once (06 §6.2). No code (m-v1 1.8): through the tunnel the box's Access
/// login already let the person in, and [gate] carries its token.
Future<Pairing> pairDevice(
  Uri base, {
  required String deviceName,
  required String platform,
  DeviceKey? key,
  HeadersProvider? gate,
  BoxApi Function(Uri base)? api,
}) async {
  final device = key ?? DeviceKey.generate();
  final client = api?.call(base) ?? BoxApi(base, headers: gate);
  try {
    // The pairing first: a box with no phone paired yet may have nothing else open before it.
    final paired = await client.pair(
      PairRequest(devicePublicKey: device.publicKeySpki, deviceName: deviceName, platform: platform),
    );
    // The box's name; a meta that fails now does not undo a pairing that was made.
    final name = await client.meta().then((m) => m.name, onError: (Object _) => base.host);
    return Pairing(base: base, boxId: paired.boxId, deviceId: paired.deviceId, key: device, name: name);
  } finally {
    client.close();
  }
}

/// The paired device's calls (06 §6.3): it logs in by signing a challenge, holds the access token in memory, renews it
/// about [renewAhead] before its `expires_in` ends (then [renewed] fires, for the events socket to reopen with it), and
/// logs in again when the box says the token ended. A refused device (`device_revoked`) is the box's answer, for the app
/// to say.
///
/// [gate] gives the headers of what is in front of the box (Access's `cf-access-token`, plan D-m) for every call.
class BoxSession {
  BoxSession(this.pairing, {BoxApi? api, HeadersProvider? gate, this.renewAhead = const Duration(seconds: 60)})
    : _gate = gate ?? (() => const {}),
      api = api ?? BoxApi(pairing.base, headers: gate) {
    _authed = BoxApi(
      pairing.base,
      time: this.api.time,
      headers: () async => {...await _gate(), if (_token != null) 'Authorization': 'Bearer $_token'},
    );
  }

  final HeadersProvider _gate;

  final Pairing pairing;

  /// The calls without a token (meta, the login).
  final BoxApi api;
  late final BoxApi _authed;
  String? _token;
  Future<void>? _login;
  Timer? _renew;
  var _closed = false;
  final _renewed = StreamController<void>.broadcast();

  /// How long before the token's end a new one is asked for (a short token: at four fifths of its life).
  final Duration renewAhead;

  /// The access token now, if logged in.
  String? get token => _token;

  /// A new token came before the old one ended: what holds the old one (the events socket) moves to it.
  Stream<void> get renewed => _renewed.stream;

  /// Forgets the token (the box closed the socket with 4401, token ended): the next call logs in first.
  void forgetToken() => _token = null;

  /// Logs in (once at a time): a challenge, signed, for a token.
  Future<void> login() => _login ??= () async {
    try {
      final challenge = await api.challenge(pairing.deviceId);
      final signature = pairing.key.sign(challenge.message(deviceId: pairing.deviceId, boxId: pairing.boxId));
      final token = await api.token(
        AuthTokenRequest(deviceId: pairing.deviceId, nonce: challenge.nonce, signature: signature),
      );
      _token = token.accessToken;
      _renewIn(Duration(seconds: token.expiresIn));
    } finally {
      _login = null;
    }
  }();

  void _renewIn(Duration life) {
    _renew?.cancel();
    if (_closed || life <= Duration.zero) return;
    final early = life - renewAhead;
    final fourFifths = life * 4 ~/ 5;
    final ends = DateTime.now().add(life);
    _renew = Timer(early > fourFifths ? early : fourFifths, () => unawaited(_renewNow(ends)));
  }

  Future<void> _renewNow(DateTime ends) async {
    if (_closed) return;
    try {
      await login();
      if (!_closed) _renewed.add(null);
    } on Object {
      // Tried again a little later while the old token lasts; after its end, a call's 401 logs in as ever.
      final left = ends.difference(DateTime.now());
      if (!_closed && left > const Duration(seconds: 2)) {
        _renew = Timer(left ~/ 2, () => unawaited(_renewNow(ends)));
      }
    }
  }

  /// `GET /snapshot`, logged in (again when the token ended).
  Future<Snapshot> snapshot() => _withToken(_authed.snapshot);

  /// `GET /briefing` (1.6): structured N4 micro-briefing, optionally scoped since [since].
  Future<Briefing> getBriefing({Seq? since}) => _withToken(() => _authed.briefing(since: since));

  /// `GET /agents/{id}/screen` (1.3): the redacted screen; null when unchanged since [since] (304).
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) =>
      _withToken(() => _authed.screen(agentId, lines: lines, since: since));

  /// `POST /sysop/goals`: a goal in words, [agentHint] the pointed agent. While a goal runs, it steers it.
  Future<CommandAck> sendGoal(String text, {String? agentHint}) =>
      _command('sysop/goals', GoalRequest(text: text, agentHint: agentHint).toJson());

  /// `POST /sysop/stop`: ends the sysop's turn at once.
  Future<CommandAck> stop() => _command('sysop/stop', const {});

  /// `POST /approvals/{id}`: allow or cancel the held action. [stepUp]: the person passed the step-up (needed to allow
  /// a `high` risk).
  Future<CommandAck> decide(String approvalId, {required bool allow, bool stepUp = false}) => _command(
    'approvals/${Uri.encodeComponent(approvalId)}',
    DecisionRequest(decision: allow ? 'allow' : 'cancel').toJson(),
    stepUp: stepUp,
  );

  /// `POST /questions/{id}`: the sysop's question answered, in words or by an option's text.
  Future<CommandAck> answer(String questionId, String text) =>
      _command('questions/${Uri.encodeComponent(questionId)}', AnswerRequest(answer: text).toJson());

  /// `POST /agents/{id}/send`: straight to a tab, as a line to run or as keys (its own dialog). [stepUp]: needed into
  /// a `blocked` agent.
  /// [attachments] (1.14, `uploads`, `run` only): box paths [upload] gave, 1 to 5; [text] may then be empty.
  Future<CommandAck> send(
    String agentId,
    SendMode mode,
    String text, {
    bool stepUp = false,
    List<String>? attachments,
  }) => _command(
    'agents/${Uri.encodeComponent(agentId)}/send',
    SendRequest(mode: mode.name, text: text, attachments: attachments).toJson(),
    stepUp: stepUp,
  );

  /// `PUT /agents/{id}/size` (1.4): the tab's PTY at [cols] × [rows], this device its active one, for 60 s; sent again
  /// to keep it (and when the size changes).
  Future<CommandAck> holdSize(String agentId, int cols, int rows) => _command(
    'agents/${Uri.encodeComponent(agentId)}/size',
    SizeRequest(cols: cols, rows: rows).toJson(),
    method: 'PUT',
  );

  /// `DELETE /agents/{id}/size` (1.4): the size given back, at once.
  Future<CommandAck> releaseSize(String agentId) =>
      _command('agents/${Uri.encodeComponent(agentId)}/size', null, method: 'DELETE');

  /// `POST /agents/{id}/summary`: the sysop's summary of a tab, now; it comes as the agent's update.
  Future<CommandAck> requestSummary(String agentId) =>
      _command('agents/${Uri.encodeComponent(agentId)}/summary', const {});

  /// `POST /voice/audio`: a recording (WAV, 16 kHz mono 16-bit) for the sysop, [agentHint] the pointed agent.
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint}) =>
      _signedCall((sign) => _authed.voice(wav, agentHint: agentHint, sign: sign));

  /// `POST /agents` (1.7): opens a shell or an agent; its id comes back at once (the tab itself through the journal).
  /// [newFolder] (1.18, `agents.new_folder`): [cwd] does not exist yet, and the box makes it first.
  Future<CreateAgentResult> createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
    NewFolderRequest? newFolder,
  }) => _commandAs(
    'agents',
    CreateAgentRequest(
      kind: kind,
      cwd: cwd,
      title: title,
      worktreeChoice: worktreeChoice,
      resume: resume,
      newFolder: newFolder,
    ).toJson(),
    CreateAgentResult.fromJson,
  );

  /// `POST /agents/{id}/close` (1.7; `park` is 1.10, `agents.park`).
  Future<CommandAck> closeAgent(String agentId, {bool? dropPin, bool? park, bool stepUp = false}) => _command(
    'agents/${Uri.encodeComponent(agentId)}/close',
    CloseAgentRequest(dropPin: dropPin, park: park).toJson(),
    stepUp: stepUp,
  );

  /// `POST /agents/{id}/rename` (1.7).
  Future<CommandAck> renameAgent(String agentId, String title) =>
      _command('agents/${Uri.encodeComponent(agentId)}/rename', RenameAgentRequest(title: title).toJson());

  /// `POST /agents/{id}/interrupt` (1.7): Esc to the tab, whatever it does.
  Future<CommandAck> interruptAgent(String agentId) =>
      _command('agents/${Uri.encodeComponent(agentId)}/interrupt', const {});

  /// `POST /agents/{id}/dialog/{option_id}` (1.7): answers the agent's open dialog [dialogId] with one of its options
  /// in one gesture; `dialog_expired` if it is no longer the one open. [stepUp]: the person passed the step-up.
  Future<CommandAck> respondDialog(String agentId, String optionId, {required String dialogId, bool stepUp = false}) =>
      _command(
        'agents/${Uri.encodeComponent(agentId)}/dialog/${Uri.encodeComponent(optionId)}',
        RespondDialogRequest(dialogId: dialogId).toJson(),
        stepUp: stepUp,
      );

  /// `POST /parked/{pin_id}/wake` (1.7): wakes a parked session (no goal, no sysop).
  Future<WakeParkedResult> wakeParked(String pinId, {String? worktreeChoice}) => _commandAs(
    'parked/${Uri.encodeComponent(pinId)}/wake',
    WakeParkedRequest(worktreeChoice: worktreeChoice).toJson(),
    WakeParkedResult.fromJson,
  );

  /// `POST /worktrees/{id}/merge` (1.7): merges a pending worktree. A conflict is a result (`conflict: true`, the
  /// repository left clean), not an error.
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) => _commandAs(
    'worktrees/${Uri.encodeComponent(worktreeId)}/merge',
    MergeWorktreeRequest(squash: squash, clean: clean).toJson(),
    MergeWorktreeResult.fromJson,
  );

  /// `POST /sysop/reset` (1.7): a new conversation with the sysop.
  Future<CommandAck> resetSysop() => _command('sysop/reset', const {});

  /// `PATCH /sysop/config` (1.7): what the sysop may do alone.
  Future<CommandAck> updateSysopConfig(Autonomy autonomy) =>
      updateSysopSettings(UpdateSysopConfigRequest(autonomy: autonomy));

  /// `PATCH /sysop/config` (1.14): any of autonomy, brain, model, countdown, autoname, autocontext and summaries, as
  /// [request] carries them (at least one).
  Future<CommandAck> updateSysopSettings(UpdateSysopConfigRequest request) =>
      _command('sysop/config', request.toJson(), method: 'PATCH');

  /// `POST /voice/transcribe` (1.7): a recording's words and confidence, to show before they become a goal. Signed
  /// anew at each call: a retry is a new command with a new key.
  Future<VoiceTranscriptResult> transcribeVoice(Uint8List wav, {String? agentHint}) =>
      _signedCall((sign) => _authed.transcribe(wav, agentHint: agentHint, sign: sign));

  // ---- 1.9 (04 §4.7): files, previews, usage, worktree detail ----

  /// `GET /files/stat` (1.9): what [path] points at; relative to [cwd] (an agent's folder) when it is relative.
  Future<FileStat> fileStat(String path, {String? cwd}) => _withToken(() => _authed.fileStat(path, cwd: cwd));

  /// `GET /files/list` (1.9): a folder's entries.
  Future<FileList> fileList(String path) => _withToken(() => _authed.fileList(path));

  /// `GET /files/read` (1.9): a text file's first [max] bytes.
  Future<FileText> fileRead(String path, {int? max}) => _withToken(() => _authed.fileRead(path, max: max));

  /// `GET /files/raw` (1.9): the file's bytes and type.
  Future<FileBytes> fileRaw(String path) => _withToken(() => _authed.fileRaw(path));

  /// `GET /previews` (1.9): the dev servers, probed now.
  Future<PreviewList> previews() => _withToken(_authed.previews);

  /// `GET /usage` (1.9): spend and tokens of [period].
  Future<UsageReport> usage({UsagePeriod period = UsagePeriod.week}) => _withToken(() => _authed.usage(period: period));

  /// `GET /box/settings` (1.12): the box's languages, default agent, worktree mode and facts.
  Future<BoxSettings> boxSettings() => _withToken(() => _authed.boxSettings());

  /// `PATCH /box/settings` (1.12, `box.settings`): changes what [request] carries; the settings after it.
  Future<BoxSettings> updateBoxSettings(UpdateBoxSettingsRequest request, {bool stepUp = false}) =>
      _commandAs('box/settings', request.toJson(), BoxSettings.fromJson, method: 'PATCH', stepUp: stepUp);

  /// `GET /worktrees/{id}` (1.9): the worktree in full, and its main checkout's push.
  Future<WorktreeDetail> worktree(String worktreeId) => _withToken(() => _authed.worktree(worktreeId));

  /// `GET /worktrees/{id}/diff` (1.9): the unified diff against the base, of [file] or of all.
  Future<WorktreeDiff> worktreeDiff(String worktreeId, {String? file}) =>
      _withToken(() => _authed.worktreeDiff(worktreeId, file: file));

  /// `POST /worktrees/{id}/push` (1.9): pushes the repository's main checkout (what the worktree merges into); its
  /// progress is the detail's `main.push`.
  Future<PushStarted> pushWorktree(String worktreeId) =>
      _commandAs('worktrees/${Uri.encodeComponent(worktreeId)}/push', const {}, PushStarted.fromJson);

  /// `POST /worktrees/{id}/sync` (1.9): merges the base in, or [rebase]s onto it. A conflict is a result (`ok: false`,
  /// its files, the worktree left as it was), not an error.
  Future<SyncWorktreeResult> syncWorktree(String worktreeId, {bool? rebase}) => _commandAs(
    'worktrees/${Uri.encodeComponent(worktreeId)}/sync',
    SyncWorktreeRequest(rebase: rebase).toJson(),
    SyncWorktreeResult.fromJson,
  );

  /// `POST /worktrees/{id}/remove` (1.9): deletes the worktree and its branch, `confirm: true` always (the person
  /// confirmed before this is called); [force] loses uncommitted and unmerged work.
  Future<CommandAck> removeWorktree(String worktreeId, {bool? force}) =>
      _command('worktrees/${Uri.encodeComponent(worktreeId)}/remove', RemoveWorktreeRequest(force: force).toJson());

  // ---- 1.10 (04 §4.8): preview writes, park/parked writes, worktree commit/resolve, repo main/merge-all ----

  /// `POST /previews/{port}/share` (1.10, `previews.manage`): shares a detected port as a preview.
  Future<PreviewShareResult> sharePreview(int port, {bool stepUp = false}) =>
      _commandAs('previews/$port/share', const {}, PreviewShareResult.fromJson, stepUp: stepUp);

  /// `DELETE /previews/{port}` (1.10, `previews.manage`): stops sharing [port]; [confirm] must be true while it still
  /// answers (`up` or `listening`).
  Future<PreviewRemoveResult> removePreview(int port, {bool confirm = false, bool stepUp = false}) => _commandAs(
    'previews/$port',
    RemovePreviewRequest(confirm: confirm ? true : null).toJson(),
    PreviewRemoveResult.fromJson,
    method: 'DELETE',
    stepUp: stepUp,
  );

  /// `POST /previews/prune` (1.10, `previews.manage`): stops sharing every port nothing listens on.
  Future<PreviewRemoveResult> prunePreviews({bool stepUp = false}) =>
      _commandAs('previews/prune', const {}, PreviewRemoveResult.fromJson, stepUp: stepUp);

  /// `PATCH /parked/{pin_id}` (1.10, `agents.park`): renames a parked session (1 to 60 characters).
  Future<CommandAck> renameParked(String pinId, String title, {bool stepUp = false}) => _command(
    'parked/${Uri.encodeComponent(pinId)}',
    RenameParkedRequest(title: title).toJson(),
    method: 'PATCH',
    stepUp: stepUp,
  );

  /// `DELETE /parked/{pin_id}` (1.10, `agents.park`): forgets a parked session (`confirm: true` always, after the
  /// person confirmed).
  Future<CommandAck> forgetParked(String pinId, {bool stepUp = false}) => _command(
    'parked/${Uri.encodeComponent(pinId)}',
    const ForgetParkedRequest().toJson(),
    method: 'DELETE',
    stepUp: stepUp,
  );

  /// `POST /worktrees/{id}/commit` (1.10, `worktrees.commit`): asks the worktree's own agent to commit; [thenMerge]
  /// queues a merge for when it finishes.
  Future<WorktreeAgentResult> commitWorktree(
    String worktreeId, {
    bool thenMerge = false,
    bool? squash,
    bool? clean,
    bool stepUp = false,
  }) => _commandAs(
    'worktrees/${Uri.encodeComponent(worktreeId)}/commit',
    CommitWorktreeRequest(
      thenMerge: thenMerge ? MergeWorktreeRequest(squash: squash, clean: clean) : null,
    ).toJson(),
    WorktreeAgentResult.fromJson,
    stepUp: stepUp,
  );

  /// `POST /worktrees/{id}/resolve` (1.10, `worktrees.commit`): asks the worktree's own agent to resolve its conflict
  /// with its base.
  Future<WorktreeAgentResult> resolveWorktree(String worktreeId, {bool stepUp = false}) => _commandAs(
    'worktrees/${Uri.encodeComponent(worktreeId)}/resolve',
    const {},
    WorktreeAgentResult.fromJson,
    stepUp: stepUp,
  );

  /// `DELETE /worktrees/{id}/queued-merge` (1.10, `worktrees.commit`): cancels a merge queued after a commit.
  Future<WorktreeAgentResult> cancelQueuedMerge(String worktreeId, {bool stepUp = false}) => _commandAs(
    'worktrees/${Uri.encodeComponent(worktreeId)}/queued-merge',
    null,
    WorktreeAgentResult.fromJson,
    method: 'DELETE',
    stepUp: stepUp,
  );

  /// `POST /repos/{repo}/main` (1.10, `repos.main`): runs [action] on the repository's main checkout (`undo_merge`
  /// sends `confirm: true`). Returns the started [PushJob] for `push`, null for the other actions.
  Future<PushJob?> repoMainAction(String repoId, RepoMainAction action, {bool stepUp = false}) => _commandAs(
    'repos/${Uri.encodeComponent(repoId)}/main',
    RepoMainRequest.of(action).toJson(),
    (json) => json.containsKey('job') ? PushStarted.fromJson(json).job : (CommandAck.fromJson(json), null).$2,
    stepUp: stepUp,
  );

  /// `POST /repos/{repo}/merge-all` (1.10, `repos.main`): merges every worktree of [repoId] that can be (`confirm:
  /// true` always, after the person confirmed).
  Future<MergeAllResult> mergeAllWorktrees(String repoId, {bool? squash, bool? clean, bool stepUp = false}) =>
      _commandAs(
        'repos/${Uri.encodeComponent(repoId)}/merge-all',
        MergeAllRequest(squash: squash, clean: clean).toJson(),
        MergeAllResult.fromJson,
        stepUp: stepUp,
      );

  // ---- 1.14 (04 §4.11): sysop activity, repository context, uploads ----

  /// `GET /sysop/events` (1.14, `sysop.activity`): what the sysop did on its own, of [repo] (a folder's name) when
  /// given, after [since].
  Future<SysopEventList> sysopEvents({String? repo, DateTime? since}) => _withToken(
    () => _authed.getAs(
      'sysop/events',
      SysopEventList.fromJson,
      query: {'repo': ?repo, 'since': ?since?.toUtc().toIso8601String()},
    ),
  );

  /// `GET /sysop/automations` (1.14, `sysop.activity`): the schedules and triggers, active, paused and just ended.
  Future<AutomationList> automations() => _withToken(() => _authed.getAs('sysop/automations', AutomationList.fromJson));

  /// `POST /sysop/automations/{id}` (1.14): pause, resume, or cancel (`confirm: true`, after the person confirmed).
  Future<CommandAck> automationAction(String automationId, AutomationAction action) =>
      _command('sysop/automations/${Uri.encodeComponent(automationId)}', AutomationActionRequest.of(action).toJson());

  /// `GET /sysop/notes` (1.14, `sysop.activity`): the sysop's notes, by name.
  Future<SysopNoteList> sysopNotes() => _withToken(() => _authed.getAs('sysop/notes', SysopNoteList.fromJson));

  /// `DELETE /sysop/notes/{name}` (1.14): deletes a note, `confirm: true` always (the person confirmed first).
  Future<CommandAck> deleteSysopNote(String name) =>
      _command('sysop/notes/${Uri.encodeComponent(name)}', const DeleteSysopNoteRequest().toJson(), method: 'DELETE');

  /// `GET /repos/{repo}/context` (1.14, `repos.context`): the repository's orientation, its state and age.
  Future<RepoContextDetail> repoContext(String repoId) =>
      _withToken(() => _authed.getAs('repos/${Uri.encodeComponent(repoId)}/context', RepoContextDetail.fromJson));

  /// `POST /repos/{repo}/context/rewrite` (1.14, `repos.context`): writes it again in the background; [repoContext]
  /// says `writing` until it is `ready`.
  Future<CommandAck> rewriteRepoContext(String repoId) =>
      _command('repos/${Uri.encodeComponent(repoId)}/context/rewrite', const {});

  /// `POST /uploads` (1.14, `uploads`): an image or a file (10 MiB at most), for [send]'s `attachments`.
  Future<UploadResult> upload(Uint8List bytes, {required String mime, String? filename}) =>
      _signedCall((sign) => _authed.upload(bytes, mime: mime, filename: filename, sign: sign));

  // ---- 1.14 (04 §4.11): box administration, `box.admin`; every write is signed with step-up ----

  /// `GET /jobs` (1.14): the administration's jobs, running first.
  Future<JobList> jobs() => _withToken(() => _authed.getAs('jobs', JobList.fromJson));

  /// `GET /jobs/{id}` (1.14): one job, its phases and the end of its log.
  Future<AdminJob> job(String jobId) =>
      _withToken(() => _authed.getAs('jobs/${Uri.encodeComponent(jobId)}', JobResponse.fromJson)).then((r) => r.job);

  /// [jobId] read every [every] until it ends: each reading, the last one ended (`ok`, `failed`, `cancelled`). A
  /// refusal of a read (`job_lost`) ends the stream with it.
  Stream<AdminJob> followJob(String jobId, {Duration every = const Duration(seconds: 1)}) async* {
    while (true) {
      final j = await job(jobId);
      yield j;
      if (j.state != JobState.running) return;
      await Future<void>.delayed(every);
    }
  }

  /// `POST /jobs/{id}/cancel` (1.14): cancels a cancellable job, `confirm: true` always; the job as it is then.
  Future<AdminJob> cancelJob(String jobId) =>
      _admin('jobs/${Uri.encodeComponent(jobId)}/cancel', const CancelJobRequest().toJson());

  /// `POST /box/restart` (1.14): restarts the box, `confirm: true` always. It answers before it goes; then the link
  /// drops and comes back.
  Future<AdminJob> restartBox() => _admin('box/restart', const RestartBoxRequest().toJson());

  /// `GET /stacks` (1.14): the store and the projects with a devenv.
  Future<StackList> stacks() => _withToken(() => _authed.getAs('stacks', StackList.fromJson));

  /// `POST /stacks/project` (1.14): trusts or builds a project of [stacks].
  Future<AdminJob> stackProject(String path, StackProjectAction action) =>
      _admin('stacks/project', StackProjectRequest(path: path, action: action).toJson());

  /// `POST /stacks/gc` (1.14): frees the store's unused space, `confirm: true` always.
  Future<AdminJob> stackGc() => _admin('stacks/gc', const StackGcRequest().toJson());

  /// `GET /packages` (1.14): the box-wide packages.
  Future<PackageList> packages() => _withToken(() => _authed.getAs('packages', PackageList.fromJson));

  /// `GET /packages/search?q=` (1.14): nixpkgs' packages that match [query].
  Future<PackageSearchResult> searchPackages(String query) =>
      _withToken(() => _authed.getAs('packages/search', PackageSearchResult.fromJson, query: {'q': query}));

  /// `POST /packages/{name}` (1.14): adds or removes a package (remove sends `confirm: true`).
  Future<AdminJob> packageAction(String name, PackageAction action) =>
      _admin('packages/${Uri.encodeComponent(name)}', PackageActionRequest.of(action).toJson());

  /// `GET /addons` (1.14): the addons, installed or not.
  Future<AddonList> addons() => _withToken(() => _authed.getAs('addons', AddonList.fromJson));

  /// `POST /addons/{name}` (1.14): turns an addon on or off.
  Future<AdminJob> addonAction(String name, AddonAction action) =>
      _admin('addons/${Uri.encodeComponent(name)}', AddonActionRequest(action: action).toJson());

  /// `GET /models` (1.14): the local models, the loaded one and the headroom.
  Future<ModelList> models() => _withToken(() => _authed.getAs('models', ModelList.fromJson));

  /// `GET /models/search?q=` (1.14): Hugging Face's GGUF files that match [query], each with whether it fits.
  Future<ModelSearchResult> searchModels(String query) =>
      _withToken(() => _authed.getAs('models/search', ModelSearchResult.fromJson, query: {'q': query}));

  /// `POST /models/{id}` (1.14): load, unload, default, or remove (`confirm: true`). The job of a long one; null when
  /// the box did it at once (its `ack`).
  Future<AdminJob?> modelAction(String modelId, ModelAction action) =>
      _adminMaybe('models/${Uri.encodeComponent(modelId)}', ModelActionRequest.of(action).toJson());

  /// `POST /models/add` (1.14): downloads a `.gguf` by [ref] into the catalogue, as [name] when given.
  Future<AdminJob> addModel(String ref, {String? name}) =>
      _admin('models/add', ModelAddRequest(ref: ref, name: name).toJson());

  /// `POST /models/engine` (1.14): updates (a job) or resets (`confirm: true`; null, its `ack`) an inference engine.
  Future<AdminJob?> modelEngine(ModelEngineAction action, {ModelEngineBackend? backend, String? version}) =>
      _adminMaybe('models/engine', ModelEngineRequest.of(action, backend: backend, version: version).toJson());

  /// A `box.admin` write: signed with step-up, always (the app asked the platform's biometric or PIN first).
  Future<AdminJob> _admin(String path, Map<String, Object?> body) =>
      _commandAs(path, body, (json) => JobResponse.fromJson(json).job, stepUp: true);

  /// A `box.admin` write answered by a job, or by an ack when it was quick (null).
  Future<AdminJob?> _adminMaybe(String path, Map<String, Object?> body) => _commandAs(
    path,
    body,
    (json) => json.containsKey('job') ? JobResponse.fromJson(json).job : (CommandAck.fromJson(json), null).$2,
    stepUp: true,
  );

  /// Signs with the device key in the box's time (the skew its last answer showed).
  late final CommandSigner _signer = CommandSigner(
    key: pairing.key,
    deviceId: pairing.deviceId,
    boxId: pairing.boxId,
    now: api.time.now,
  );

  Future<CommandAck> _command(String path, Map<String, Object?>? body, {bool stepUp = false, String method = 'POST'}) =>
      _signedCall((sign) => _authed.command(path, body, sign, method: method), stepUp: stepUp);

  Future<T> _commandAs<T>(
    String path,
    Map<String, Object?>? body,
    T Function(Map<String, Object?>) read, {
    bool stepUp = false,
    String method = 'POST',
  }) => _signedCall((sign) => _authed.commandAs(path, body, sign, read, method: method), stepUp: stepUp);

  /// A signed command, sent again only when the box surely did not apply it: a new login after an ended token, or once
  /// more with a fresh ts after `stale_signature` (the box's clock, learned from that answer). Each try has a new key.
  Future<T> _signedCall<T>(Future<T> Function(CommandSigning sign) call, {bool stepUp = false}) {
    String sign(String method, String pathAndQuery, Uint8List body) =>
        _signer.sign(method: method, pathAndQuery: pathAndQuery, body: body, stepUp: stepUp);
    Future<T> once() async {
      try {
        return await call(sign);
      } on BoxApiException catch (e) {
        if (e.error.code != 'stale_signature') rethrow;
        return call(sign);
      }
    }

    return _withToken(once);
  }

  Future<T> _withToken<T>(Future<T> Function() call) async {
    if (_token == null) await login();
    try {
      return await call();
    } on BoxApiException catch (e) {
      // Only an ended token is worth a new login: a stale signature is a 401 too, and the caller's to handle.
      if (e.status != 401 || e.error.code == 'stale_signature') rethrow;
      _token = null;
      await login();
      return call();
    }
  }

  void close() {
    _closed = true;
    _renew?.cancel();
    unawaited(_renewed.close());
    api.close();
    _authed.close();
  }
}

/// How [BoxSession.send] types into a tab: `run` a line (and Enter, queued while the agent works), or `input` keys as
/// they are (`{Enter}`, `{Esc}`): the way to answer an agent's own dialog.
enum SendMode { run, input }
