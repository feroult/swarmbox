import 'dart:async';
import 'dart:convert';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'examples.g.dart';

/// What the fake box refuses, as the real one would answer (04 §4.1): [error] is the body's `error`.
final class FakeBoxRefusal implements Exception {
  FakeBoxRefusal(String code, String message, {bool retryable = false})
    : error = ApiError(code: code, message: message, retryable: retryable);

  final ApiError error;

  @override
  String toString() => 'FakeBoxRefusal(${error.code}: ${error.message})';
}

/// An in-memory box: the state of a real one, its journal and its live events, driven by a script (what the box
/// does) and by the app's commands (what a person does). It runs anywhere Dart runs, the web included, so it backs both
/// the tests and the app's demo mode.
///
/// Every change is an event: it goes into the journal with the next seq, is applied to the state with the same
/// [ApplyEvent.apply] the app uses, and is sent to [events]. So the state is, by construction, the first state with
/// the journal applied.
class FakeBox {
  FakeBox({required this._snapshot, required this._meta, DateTime Function()? clock, this.retention = 2000})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  /// The design's box: the agents, repositories and held approval of screens 04 and 05, as the contract's examples
  /// have them (contracts/m-v1/examples/snapshot/the-design-box.json), moved in time so that the example's moment is
  /// now: the approval still has its 47 seconds, the states are as old as on the screens.
  factory FakeBox.design({DateTime Function()? clock}) {
    final now = clock ?? (() => DateTime.now().toUtc());
    final json = example('snapshot/the-design-box.json');
    final shift = now().difference(DateTime.parse(json['server_time']! as String));
    final snapshot = Snapshot.fromJson(_shifted(json, shift)! as Map<String, Object?>);
    final meta = BoxMeta.fromJson(_shifted(example('meta/box-with-sysop.json'), shift)! as Map<String, Object?>);
    return FakeBox(
      snapshot: snapshot.copyWith(agents: [for (final a in snapshot.agents) _designSummary(a)]),
      // The demo box sums up its tabs (sysop-first-design) and serves briefings, so it says it can.
      meta: meta.copyWith(capabilities: {...meta.capabilities, 'summaries', 'briefing'}),
      clock: now,
    );
  }

  /// The design box's summaries at the moments of its screens: the example's, made just after each tab's state
  /// changed, and Auth Retry Fix's from before your last request (stale: it went back to work after it).
  static Agent _designSummary(Agent a) {
    final since = a.stateSince;
    if (since == null) return a;
    final summary = a.summary;
    if (summary != null) {
      final at = since.add(const Duration(seconds: 20));
      // The example's blocked tab asks to run `rm -rf dist` while its summary speaks of another tab's apt-get (the
      // shell's held approval): the demo says what its dialog says.
      if (a.state == AgentState.blocked && a.message != null) {
        return a.copyWith(
          summary: summary.copyWith(at: at, text: _blockedText(a.message!)),
        );
      }
      return a.copyWith(summary: summary.copyWith(at: at));
    }
    if (a.agentId != 't1') return a;
    return a.copyWith(
      summary: AgentSummary(
        text: 'Found the failing test: the expiry check uses < where it needs <=. It fixes that next.',
        attention: SummaryAttention.none,
        at: since.subtract(const Duration(minutes: 2)),
        trigger: SummaryTrigger.turn,
        state: AgentState.done,
        prompt: 1,
      ),
    );
  }

  /// What the sysop says of a tab held by its own dialog asking for [action].
  static String _blockedText(String action) {
    final command = RegExp(r'^\w+\((.+)\)$').firstMatch(action)?.group(1) ?? action;
    return 'Wants to run $command to clear the old build before rebuilding. Waiting for you to allow it or say another '
        'way.';
  }

  static final _time = RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z$');

  /// [json] with every time in it moved by [shift].
  static Object? _shifted(Object? json, Duration shift) => switch (json) {
    _ when shift == Duration.zero => json,
    final String s when _time.hasMatch(s) => const TimestampConverter().toJson(DateTime.parse(s).add(shift)),
    final Map<String, Object?> m => {for (final e in m.entries) e.key: _shifted(e.value, shift)},
    final List<Object?> l => [for (final v in l) _shifted(v, shift)],
    _ => json,
  };

  /// One of the contract's valid examples, by its path under contracts/m-v1/examples.
  static Map<String, Object?> example(String path) {
    final text = contractExamples[path];
    if (text == null) throw ArgumentError.value(path, 'path', 'not an example of the contract');
    return jsonDecode(text) as Map<String, Object?>;
  }

  /// How many events the journal keeps; a seq older than that asks for a reload, as on a real box.
  final int retention;

  Snapshot _snapshot;
  final BoxMeta _meta;
  final DateTime Function() _clock;
  final List<BoxEvent> _journal = [];
  final StreamController<BoxEvent> _live = StreamController<BoxEvent>.broadcast(sync: true);
  int _ids = 0;
  int _tabs = 0;

  /// The state now (`GET /snapshot`).
  Snapshot get snapshot => _snapshot.copyWith(serverTime: _clock(), seq: _snapshot.headSeq);

  /// Structured N4 micro-briefing (`GET /briefing`), prioritizing needs_you -> completed -> working -> worktrees_ready.
  Briefing briefing({Seq? since}) {
    final needsYou = <BriefingItem>[
      for (final a in _snapshot.pending.approvals)
        BriefingItem(
          kind: BriefingItemKind.approval,
          id: a.approvalId,
          title: 'Allow ${a.action}',
          detail: a.text,
          agentId: a.agentId,
          at: a.deadline,
        ),
      for (final q in _snapshot.pending.questions)
        BriefingItem(kind: BriefingItemKind.question, id: q.questionId, title: q.text, at: q.deadline),
      for (final a in _snapshot.agents)
        if (a.dialog != null)
          BriefingItem(
            kind: BriefingItemKind.dialog,
            id: a.dialog!.dialogId,
            title: a.title,
            detail: a.dialog!.detail ?? a.dialog!.title,
            agentId: a.agentId,
            at: a.stateSince,
          )
        else if (a.state == AgentState.blocked)
          BriefingItem(
            kind: BriefingItemKind.blocked,
            id: a.agentId,
            title: a.title,
            detail: a.summary?.text ?? a.message,
            agentId: a.agentId,
            at: a.stateSince,
          )
        else if (a.state == AgentState.stalled)
          BriefingItem(
            kind: BriefingItemKind.stalled,
            id: a.agentId,
            title: a.title,
            detail: a.summary?.text ?? a.message,
            agentId: a.agentId,
            at: a.stateSince,
          )
        else if (a.state == AgentState.error)
          BriefingItem(
            kind: BriefingItemKind.error,
            id: a.agentId,
            title: a.title,
            detail: a.summary?.text ?? a.message,
            agentId: a.agentId,
            at: a.stateSince,
          ),
    ];
    final completed = <BriefingItem>[
      for (final a in _snapshot.agents)
        if (a.state == AgentState.done)
          BriefingItem(
            kind: BriefingItemKind.done,
            id: a.agentId,
            title: a.title,
            detail: a.summary?.text ?? a.message,
            agentId: a.agentId,
            at: a.stateSince,
          ),
    ];
    final working = <BriefingItem>[
      for (final a in _snapshot.agents)
        if (a.state == AgentState.working)
          BriefingItem(
            kind: BriefingItemKind.working,
            id: a.agentId,
            title: a.title,
            detail: a.message,
            agentId: a.agentId,
            at: a.stateSince,
          ),
    ];
    final worktreesReady = <BriefingWorktree>[
      for (final w in _snapshot.worktrees)
        BriefingWorktree(
          worktreeId: w.worktreeId,
          folderId: w.folderId,
          branch: w.branch,
          base: w.base,
          ahead: w.ahead,
          canMerge: w.canMerge,
          conflicts: w.conflicts,
        ),
    ];
    final parts = <String>[
      if (needsYou.isNotEmpty) '${needsYou.length} need you',
      if (completed.isNotEmpty) '${completed.length} done',
      if (working.isNotEmpty) '${working.length} working',
      if (worktreesReady.isNotEmpty)
        '${worktreesReady.length} ${worktreesReady.length == 1 ? 'worktree' : 'worktrees'} ready',
    ];
    final rawHeadline = parts.isEmpty ? 'All quiet' : parts.join(' · ');
    final headline = rawHeadline.length <= 160 ? rawHeadline : rawHeadline.substring(0, 160);
    return Briefing(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      headline: headline,
      needsYou: needsYou,
      completed: completed,
      working: working,
      worktreesReady: worktreesReady,
      sinceSeq: since ?? _snapshot.seenSeq,
    );
  }

  /// What the box is (`GET /meta`), with its journal's head now.
  BoxMeta get meta =>
      _meta.copyWith(serverTime: _clock(), seq: _snapshot.headSeq, epoch: _snapshot.epoch, headSeq: _snapshot.headSeq);

  /// Every event from now on, in seq order.
  Stream<BoxEvent> get events => _live.stream;

  /// The events after [since], or null when [since] is of another epoch or older than the journal keeps: then the
  /// client reloads the snapshot (the `reset` of 04 §4.3).
  List<BoxEvent>? journalSince(Seq since) {
    if (since.epoch != _snapshot.epoch || since.n > _snapshot.headSeq.n) return null;
    if (since.n == _snapshot.headSeq.n) return const [];
    final oldest = _journal.isEmpty ? _snapshot.headSeq.n : _journal.first.seq.n;
    if (since.n < oldest - 1) return null;
    return [
      for (final e in _journal)
        if (e.seq.n > since.n) e,
    ];
  }

  /// Records [data] as the next event: journalled, applied, sent.
  BoxEvent emit(
    EventData data, {
    EventSubject subject = const EventSubject(),
    EventOrigin origin = const EventOrigin(source: OriginSource.box),
  }) {
    final event = BoxEvent(seq: _snapshot.headSeq.next, ts: _clock(), subject: subject, origin: origin, data: data);
    _snapshot = _snapshot.apply(event);
    _journal.add(event);
    if (_journal.length > retention) _journal.removeRange(0, _journal.length - retention);
    _live.add(event);
    return event;
  }

  /// The journal is reset (the box was recreated): a new epoch, an empty journal. Clients holding an older seq reload.
  void resetJournal(String epoch) {
    _journal.clear();
    _snapshot = _snapshot.copyWith(epoch: epoch, headSeq: Seq(epoch, 0), seq: Seq(epoch, 0));
  }

  // ---- What the box does (the script) ----

  Agent agent(String agentId) => _snapshot.agents.singleWhere(
    (a) => a.agentId == agentId,
    orElse: () => throw FakeBoxRefusal('no_such_agent', 'no tab $agentId'),
  );

  /// A tab reports a new OSC 7501 status.
  BoxEvent setStatus(
    String agentId,
    AgentState state, {
    int? progress,
    String? message,
    String? blockedKind,
    int? background,
  }) {
    agent(agentId);
    return emit(
      EventData.agentStatus(
        AgentStatus(
          agentId: agentId,
          state: state,
          progress: progress,
          message: message,
          blockedKind: blockedKind,
          background: background,
          since: _clock(),
        ),
      ),
      subject: EventSubject(agentId: agentId),
    );
  }

  /// A tab opens.
  BoxEvent openTab(Agent agent) => emit(EventData.agentAdded(agent), subject: EventSubject(agentId: agent.agentId));

  /// A tab closes.
  BoxEvent closeTab(String agentId) {
    agent(agentId);
    return emit(
      EventData.agentRemoved(AgentRef(agentId: agentId)),
      subject: EventSubject(agentId: agentId),
    );
  }

  /// The sysop holds an action for you.
  BoxEvent hold(Approval approval) => emit(
    EventData.approvalPending(approval),
    subject: EventSubject(goalId: approval.goalId, agentId: approval.agentId),
    origin: const EventOrigin(source: OriginSource.sysop),
  );

  /// A held action's time runs out.
  BoxEvent expireApproval(String approvalId) {
    final approval = _pendingApproval(approvalId);
    return emit(
      EventData.approvalResolved(ApprovalResolved(approvalId: approvalId, state: ApprovalState.expired)),
      subject: EventSubject(goalId: approval.goalId, agentId: approval.agentId),
      origin: const EventOrigin(source: OriginSource.sysop),
    );
  }

  /// The sysop asks you.
  BoxEvent ask(Question question) => emit(
    EventData.questionPending(question),
    subject: EventSubject(goalId: question.goalId),
    origin: const EventOrigin(source: OriginSource.sysop),
  );

  /// The sysop takes a step (or a step ends: the same step id).
  BoxEvent step(Step step) => emit(
    EventData.goalStep(step),
    subject: EventSubject(goalId: step.goalId, agentId: step.agentId),
    origin: const EventOrigin(source: OriginSource.sysop),
  );

  /// The sysop says something about a goal.
  BoxEvent say(String goalId, String text) => emit(
    EventData.goalSay(GoalSaid(goalId: goalId, text: text)),
    subject: EventSubject(goalId: goalId),
    origin: const EventOrigin(source: OriginSource.sysop),
  );

  /// A goal ends.
  BoxEvent endGoal(String goalId, GoalState state, {String? reply}) => emit(
    EventData.goalEnded(GoalEnded(goalId: goalId, state: state, reply: reply)),
    subject: EventSubject(goalId: goalId),
    origin: const EventOrigin(source: OriginSource.sysop),
  );

  /// The sysop's state changes.
  BoxEvent setSysop({SysopState? state, String? sentence, int? queueLen}) {
    final s = _snapshot.sysop ?? (throw FakeBoxRefusal('sysop_down', 'this box has no sysop', retryable: true));
    return emit(
      EventData.sysopState(
        SysopStatus(
          up: s.up,
          bus: s.bus,
          state: state ?? s.state,
          sentence: sentence ?? s.sentence,
          autonomy: s.autonomy,
          queueLen: queueLen ?? s.queueLen,
        ),
      ),
      origin: const EventOrigin(source: OriginSource.sysop),
    );
  }

  // ---- What a person does (the app's commands) ----

  /// Allows or cancels a held action (`POST /approvals/{id}`).
  BoxEvent decide(String approvalId, {required bool allow, String deviceId = 'd_demo', String? clientId}) {
    final approval = _pendingApproval(approvalId);
    final deadline = approval.deadline;
    if (deadline != null && !_clock().isBefore(deadline)) {
      emit(
        EventData.approvalResolved(ApprovalResolved(approvalId: approvalId, state: ApprovalState.expired)),
        subject: EventSubject(goalId: approval.goalId, agentId: approval.agentId),
        origin: const EventOrigin(source: OriginSource.sysop),
      );
      throw FakeBoxRefusal('approval_expired', 'the approval ended');
    }
    return emit(
      EventData.approvalResolved(
        ApprovalResolved(
          approvalId: approvalId,
          state: allow ? ApprovalState.allowed : ApprovalState.cancelled,
          decidedBy: deviceId,
        ),
      ),
      subject: EventSubject(goalId: approval.goalId, agentId: approval.agentId),
      origin: EventOrigin(source: OriginSource.app, deviceId: deviceId, clientId: clientId),
    );
  }

  /// Answers a question (`POST /questions/{id}`): by one of its options, or in words.
  BoxEvent answer(String questionId, {int? option, String? text, String deviceId = 'd_demo', String? clientId}) {
    final question = _snapshot.pending.questions.firstWhere(
      (q) => q.questionId == questionId,
      orElse: () => throw FakeBoxRefusal('no_such_question', 'no pending question $questionId'),
    );
    if ((option == null) == (text == null)) throw FakeBoxRefusal('bad_body', 'an option or a text, not both');
    if (option != null && (option < 0 || option >= question.options.length)) {
      throw FakeBoxRefusal('bad_body', 'no option $option');
    }
    return emit(
      EventData.questionResolved(
        QuestionResolved(
          questionId: questionId,
          state: QuestionState.answered,
          answer: option != null ? question.options[option] : text,
        ),
      ),
      subject: EventSubject(goalId: question.goalId),
      origin: EventOrigin(source: OriginSource.app, deviceId: deviceId, clientId: clientId),
    );
  }

  /// Sends a goal to the sysop (`POST /sysop/goals`).
  Goal sendGoal(
    String text, {
    String? targetAgentId,
    GoalSource source = GoalSource.app,
    String deviceId = 'd_demo',
    String? clientId,
  }) {
    if (_snapshot.sysop == null) throw FakeBoxRefusal('sysop_down', 'this box has no sysop', retryable: true);
    if (text.trim().isEmpty) throw FakeBoxRefusal('bad_body', 'a goal needs words');
    if (targetAgentId != null) agent(targetAgentId);
    final goal = Goal(
      goalId: 'g_fake${++_ids}',
      clientId: clientId,
      text: text,
      source: source,
      targetAgentId: targetAgentId,
      state: GoalState.queued,
      createdAt: _clock(),
    );
    emit(
      EventData.goalCreated(goal),
      subject: EventSubject(goalId: goal.goalId, agentId: targetAgentId),
      origin: EventOrigin(source: OriginSource.app, deviceId: deviceId, clientId: clientId),
    );
    return goal;
  }

  /// Stops the sysop (`POST /sysop/stop`): every live goal ends `stopped`.
  void stop({String deviceId = 'd_demo'}) {
    if (_snapshot.sysop == null) throw FakeBoxRefusal('sysop_down', 'this box has no sysop', retryable: true);
    for (final g in [..._snapshot.sysop!.goals.where((g) => g.isLive)]) {
      emit(
        EventData.goalEnded(GoalEnded(goalId: g.goalId, state: GoalState.stopped)),
        subject: EventSubject(goalId: g.goalId),
        origin: EventOrigin(source: OriginSource.app, deviceId: deviceId),
      );
      for (final a in [..._snapshot.pending.approvals.where((a) => a.goalId == g.goalId)]) {
        emit(
          EventData.approvalResolved(ApprovalResolved(approvalId: a.approvalId, state: ApprovalState.cancelled)),
          subject: EventSubject(goalId: g.goalId, agentId: a.agentId),
          origin: EventOrigin(source: OriginSource.app, deviceId: deviceId),
        );
      }
    }
    setSysop(state: SysopState.stopped, sentence: 'stopped');
  }

  /// Types into a tab (`POST /agents/{id}/send`), as `swarmbox-tabs send` does: `input` keys into its dialog (a
  /// blocked agent goes on working), or a line to `run` (refused while its dialog is open: answer it first).
  BoxEvent send(String agentId, {required bool input, required String text}) {
    final a = agent(agentId);
    if (text.isEmpty) throw FakeBoxRefusal('bad_body', 'nothing to send');
    if (input) {
      if (a.state != AgentState.blocked) {
        return setStatus(
          agentId,
          a.state,
          progress: a.progress,
          message: a.message,
          blockedKind: a.blockedKind,
          background: a.background,
        );
      }
      return setStatus(agentId, AgentState.working, message: 'answered: $text');
    }
    if (a.state == AgentState.blocked) throw FakeBoxRefusal('dialog_open', 'a dialog is open in $agentId');
    return setStatus(agentId, AgentState.working, message: text);
  }

  /// The sysop's summary of a tab changes: the agent's update (sysop-first-design §3.7).
  BoxEvent setSummary(String agentId, AgentSummary? summary) {
    final a = agent(agentId);
    return emit(
      EventData.agentUpdated(a.copyWith(summary: summary)),
      subject: EventSubject(agentId: agentId),
      origin: const EventOrigin(source: OriginSource.sysop),
    );
  }

  /// A summary asked for now (`POST /agents/{id}/summary`): made at once, from the tab's state, `trigger: asked`.
  BoxEvent requestSummary(String agentId) {
    final a = agent(agentId);
    if (_snapshot.sysop == null) throw FakeBoxRefusal('sysop_down', 'this box has no sysop', retryable: true);
    final (text, attention) = switch (a.state) {
      AgentState.blocked => (
        'Waits on its own dialog: ${a.message ?? 'a question'}. It needs your answer.',
        SummaryAttention.waiting,
      ),
      AgentState.error => ('Stopped on an error: ${a.message ?? 'see the screen'}.', SummaryAttention.failed),
      AgentState.done => ('Finished: ${a.message ?? 'nothing left to do'}. Worth a look.', SummaryAttention.review),
      AgentState.working => ('Working: ${a.message ?? 'busy'}. Nothing for you yet.', SummaryAttention.none),
      _ => ('Idle in ${a.cwd}. Nothing for you.', SummaryAttention.none),
    };
    return setSummary(
      agentId,
      AgentSummary(
        text: text,
        attention: attention,
        at: _clock(),
        trigger: SummaryTrigger.asked,
        state: a.state,
        prompt: 1,
      ),
    );
  }

  /// The words a recording carried, as the box's Whisper would hear them: a goal from the voice (`app.voice`).
  Goal sendVoice(String transcript, {String? agentHint, String deviceId = 'd_demo'}) =>
      sendGoal(transcript, targetAgentId: agentHint, source: GoalSource.appVoice, deviceId: deviceId);

  /// A tab's redacted screen (`GET /agents/{id}/screen`): lines made from its state, as an agent would show them, and
  /// their `sig`.
  AgentScreen screen(String agentId, {int lines = 80}) {
    final a = agent(agentId);
    final all = _screenLines(a);
    final shown = all.length > lines ? all.sublist(all.length - lines) : all;
    final sig = [
      1,
      2,
    ].map((salt) => Object.hash(salt, Object.hashAll(shown)).toUnsigned(32).toRadixString(16).padLeft(8, '0')).join();
    return AgentScreen(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      agentId: agentId,
      lines: shown,
      sig: sig,
      altScreen: false,
    );
  }

  static List<String> _screenLines(Agent a) => switch (a.state) {
    AgentState.blocked => [
      '> ${a.title.toLowerCase()}',
      '',
      '● ${a.message ?? 'Bash(…)'}',
      '',
      '  Do you want to proceed?',
      '  ❯ 1. Yes',
      "    2. Yes, and don't ask again this session",
      '    3. No, and tell the agent what to do differently (esc)',
    ],
    AgentState.working => [
      '> ${a.title.toLowerCase()}',
      '',
      '● Bash(${a.message ?? 'working'})',
      if (a.progress != null) '  └ ${'.' * (a.progress! ~/ 4)} ${a.progress}%',
      '',
      '✻ Running…',
    ],
    _ => [
      '> ${a.title.toLowerCase()}',
      '',
      if (a.message != null) '● ${a.message}',
      '  ⎿ ~/NOTES.md · https://swarmbox.dev/docs', // a path and a URL, to show the links
      '',
      '> ',
    ],
  };

  // ---- Deterministic commands (1.7): what the box does with no sysop, no goal ----

  /// Opens a tab (`POST /agents`): a shell or an agent, in [cwd] (the first folder's when absent).
  Agent createAgent({required String kind, String? cwd, String? title, String? worktreeChoice, String? resume}) {
    final agentKind = switch (kind) {
      'shell' => AgentKind.shell,
      'claude' => AgentKind.claude,
      'codex' => AgentKind.codex,
      'opencode' => AgentKind.opencode,
      'agy' => AgentKind.agy,
      'agent' => AgentKind.claude,
      _ => throw FakeBoxRefusal('bad_body', 'no such kind: $kind'),
    };
    final folder = cwd == null
        ? _snapshot.folders.firstOrNull
        : _snapshot.folders.where((f) => f.path == cwd).firstOrNull ?? _snapshot.folders.firstOrNull;
    final highest = _snapshot.agents.fold<int>(0, (m, a) {
      final n = int.tryParse(a.agentId.substring(1), radix: 36) ?? 0;
      return n > m ? n : m;
    });
    final next = [highest, _tabs].reduce((a, b) => a > b ? a : b) + 1;
    _tabs = next;
    final agent = Agent(
      agentId: 't${next.toRadixString(36)}',
      index: _snapshot.agents.fold<int>(0, (m, a) => a.index > m ? a.index : m) + 1,
      title: (title == null || title.trim().isEmpty) ? (kind == 'shell' ? 'Shell' : 'New session') : title.trim(),
      kind: agentKind,
      state: AgentState.idle,
      cwd: cwd ?? folder?.path ?? '~',
      folderId: folder?.folderId ?? 'f_demo',
      isActive: false,
      stateSince: _clock(),
    );
    openTab(agent);
    return agent;
  }

  /// Closes a tab (`POST /agents/{id}/close`): a pinned agent is parked, to wake later, unless [dropPin].
  BoxEvent closeAgent(String agentId, {bool? dropPin}) {
    final a = agent(agentId);
    final closed = closeTab(agentId);
    final pinId = a.pinId;
    if (pinId == null || dropPin == true || a.kind == AgentKind.shell) return closed;
    return emit(
      EventData.parkedUpdated(
        Parked(
          pinId: pinId,
          title: a.title,
          kind: a.kind,
          cwd: a.cwd,
          folderId: a.folderId,
          resume: ResumeMode.withConversation,
          missingCwd: false,
          worktree: a.worktree,
        ),
      ),
      origin: const EventOrigin(source: OriginSource.app),
    );
  }

  /// Renames a tab (`POST /agents/{id}/rename`): 1 to 60 characters.
  BoxEvent renameAgent(String agentId, String title) {
    final a = agent(agentId);
    final t = title.trim();
    if (t.isEmpty || t.length > 60) throw FakeBoxRefusal('bad_body', 'a title of 1 to 60 characters');
    return emit(
      EventData.agentUpdated(a.copyWith(title: t)),
      subject: EventSubject(agentId: agentId),
      origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
    );
  }

  /// Esc into a tab (`POST /agents/{id}/interrupt`): a working agent goes idle.
  BoxEvent interruptAgent(String agentId) {
    final a = agent(agentId);
    if (a.state != AgentState.working) {
      return setStatus(
        agentId,
        a.state,
        progress: a.progress,
        message: a.message,
        blockedKind: a.blockedKind,
        background: a.background,
      );
    }
    return setStatus(agentId, AgentState.idle, message: 'interrupted');
  }

  /// Answers the open dialog of a tab with one of its options (`POST /agents/{id}/dialog/{option_id}`): refused
  /// (`dialog_expired`) when [dialogId] is not the dialog open now.
  BoxEvent respondDialog(String agentId, String optionId, {required String dialogId, String deviceId = 'd_demo'}) {
    final a = agent(agentId);
    final dialog = a.dialog;
    if (dialog == null || dialog.dialogId != dialogId) {
      throw FakeBoxRefusal('dialog_expired', 'that dialog is no longer open');
    }
    if (!dialog.options.any((o) => o.id == optionId)) throw FakeBoxRefusal('bad_body', 'no option $optionId');
    final resolved = emit(
      EventData.agentDialogResolved(
        AgentDialogResolved(agentId: agentId, dialogId: dialogId, optionId: optionId, by: deviceId),
      ),
      subject: EventSubject(agentId: agentId),
      origin: EventOrigin(source: OriginSource.app, deviceId: deviceId),
    );
    setStatus(agentId, AgentState.working, message: 'answered: $optionId');
    return resolved;
  }

  /// Wakes a parked session (`POST /parked/{pin_id}/wake`): its tab opens and the parked record goes.
  ({Agent agent, bool alreadyLive}) wakeParked(String pinId, {String? worktreeChoice}) {
    final live = _snapshot.agents.where((a) => a.pinId == pinId).firstOrNull;
    if (live != null) return (agent: live, alreadyLive: true);
    final p = _snapshot.parked.firstWhere(
      (p) => p.pinId == pinId,
      orElse: () => throw FakeBoxRefusal('no_such_pin', 'no parked session $pinId'),
    );
    if (p.missingCwd) throw FakeBoxRefusal('cwd_missing', 'its folder is gone');
    emit(
      EventData.parkedRemoved(ParkedRef(pinId: pinId)),
      origin: const EventOrigin(source: OriginSource.app),
    );
    final opened = createAgent(kind: p.kind.name, cwd: p.cwd, title: p.title, worktreeChoice: worktreeChoice);
    final woken = opened.copyWith(pinId: pinId, folderId: p.folderId ?? opened.folderId, worktree: p.worktree);
    emit(EventData.agentUpdated(woken), subject: EventSubject(agentId: woken.agentId));
    return (agent: woken, alreadyLive: false);
  }

  /// Merges a pending worktree (`POST /worktrees/{id}/merge`): clean, it is removed; with a conflict it stays and the
  /// result says so (the repository is left as it was).
  MergeWorktreeResult mergeWorktree(String worktreeId, {bool? squash, bool? clean}) {
    final w = _snapshot.worktrees.firstWhere(
      (w) => w.worktreeId == worktreeId,
      orElse: () => throw FakeBoxRefusal('no_such_worktree', 'no worktree $worktreeId'),
    );
    if (!w.canMerge || w.conflicts > 0) {
      return MergeWorktreeResult(
        serverTime: _clock(),
        seq: _snapshot.headSeq,
        ok: false,
        merged: false,
        conflict: true,
        files: [for (var i = 1; i <= w.conflicts; i++) 'conflict-$i'],
        message: '${w.conflicts} file(s) conflict with ${w.base}',
      );
    }
    emit(
      EventData.worktreeRemoved(WorktreeRef(worktreeId: worktreeId)),
      origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
    );
    return MergeWorktreeResult(serverTime: _clock(), seq: _snapshot.headSeq, ok: true, merged: true, conflict: false);
  }

  /// A new conversation with the sysop (`POST /sysop/reset`).
  BoxEvent resetSysop() => setSysop(state: SysopState.idle, sentence: 'new conversation', queueLen: 0);

  /// What the sysop may do alone (`PATCH /sysop/config`).
  BoxEvent updateSysopConfig(Autonomy autonomy) {
    final s = _snapshot.sysop ?? (throw FakeBoxRefusal('sysop_down', 'this box has no sysop', retryable: true));
    if (autonomy == Autonomy.unknown) throw FakeBoxRefusal('bad_body', 'no such autonomy');
    return emit(
      EventData.sysopState(
        SysopStatus(
          up: s.up,
          bus: s.bus,
          state: s.state,
          sentence: s.sentence,
          autonomy: autonomy,
          queueLen: s.queueLen,
        ),
      ),
      origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
    );
  }

  /// A recording's words in preview (`POST /voice/transcribe`): the transcript and its confidence, no goal made.
  VoiceTranscriptResult transcribeVoice(String transcript, {double confidence = 0.94, bool riskyHint = false}) =>
      VoiceTranscriptResult(
        serverTime: _clock(),
        seq: _snapshot.headSeq,
        ok: transcript.trim().isNotEmpty,
        text: transcript,
        confidence: confidence,
        riskyHint: riskyHint,
        state: transcript.trim().isEmpty ? VoiceTranscribeState.nothingHeard : VoiceTranscribeState.transcribed,
      );

  /// Ends the live events: each listener gets its done event. It does not wait for them, so a listener that is
  /// never cancelled (a provider still alive) cannot hold it.
  void close() => unawaited(_live.close());

  Approval _pendingApproval(String approvalId) => _snapshot.pending.approvals.firstWhere(
    (a) => a.approvalId == approvalId,
    orElse: () => throw FakeBoxRefusal('no_such_approval', 'no pending approval $approvalId'),
  );
}
