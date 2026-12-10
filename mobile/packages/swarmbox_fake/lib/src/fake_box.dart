import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'examples.g.dart';

part 'demo_reads.dart';

/// What the fake box refuses, as the real one would answer (04 §4.1): [error] is the body's `error`.
final class FakeBoxRefusal implements Exception {
  FakeBoxRefusal(String code, String message, {bool retryable = false, Map<String, Object?>? details})
    : error = ApiError(code: code, message: message, retryable: retryable, details: details);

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
  FakeBox({
    required this._snapshot,
    required this._meta,
    DateTime Function()? clock,
    this.retention = 2000,
    this.commitMergeDelay = const Duration(milliseconds: 1200),
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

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
      // The demo box sums up its tabs (sysop-first-design), serves briefings, the reads of 1.9, the writes of 1.10 and
      // the box settings of 1.12, the live terminal of 1.13 and the new folders of 1.18 (and the timer-run and goal-end
      // fields of 1.15, 1.16 and 1.17, which need no capability); it shows the Studio's default theme family (1.12).
      meta: meta.copyWith(
        apiVersion: '1.18',
        theme: BoxTheme.catppuccin,
        capabilities: {
          ...meta.capabilities,
          'summaries',
          'briefing',
          ...readsOf19,
          ...writesOf110,
          ...settingsOf112,
          ...streamOf113,
          ...sysopOf114,
          ...adminOf114,
          ...newFolderOf118,
        },
        // The sysop's settings of 1.14, as the contract's admin box has them.
        sysop: BoxMeta.fromJson(example('meta/box-1.14-with-admin.json')).sysop,
      ),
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

  /// The capabilities of the reads and worktree commands of 1.9 (04 §4.7).
  static const readsOf19 = {'files', 'previews', 'usage', 'worktrees.detail', 'worktrees.push'};

  /// The capabilities of the writes of 1.10 (04 §4.8).
  static const writesOf110 = {'previews.manage', 'agents.park', 'worktrees.commit', 'repos.main'};

  /// The capability of the box settings of 1.12 (04 §4.9).
  static const settingsOf112 = {'box.settings'};

  /// The live terminal of 1.13 (`WS /agents/{id}/terminal/ws`; DemoTerminal paints it).
  static const streamOf113 = {'terminal.stream'};

  /// The sysop's activity, the repositories' context and uploads of 1.14 (04 §4.11).
  static const sysopOf114 = {'sysop.activity', 'repos.context', 'uploads'};

  /// The box administration of 1.14 (04 §4.11): scope `box.admin`, step-up always.
  static const adminOf114 = {'box.admin'};

  /// A new session in a new folder (1.18, 04 §4.15): `POST /agents` with `new_folder`.
  static const newFolderOf118 = {'agents.new_folder'};

  /// One of the contract's valid examples, by its path under contracts/m-v1/examples.
  static Map<String, Object?> example(String path) {
    final text = contractExamples[path];
    if (text == null) throw ArgumentError.value(path, 'path', 'not an example of the contract');
    return jsonDecode(text) as Map<String, Object?>;
  }

  /// How many events the journal keeps; a seq older than that asks for a reload, as on a real box.
  final int retention;

  /// How long a queued commit-then-merge waits before merging in the demo box.
  final Duration commitMergeDelay;

  Snapshot _snapshot;
  BoxMeta _meta;
  final DateTime Function() _clock;
  final List<BoxEvent> _journal = [];
  final StreamController<BoxEvent> _live = StreamController<BoxEvent>.broadcast(sync: true);
  final StreamController<AgentPulseFrame> _pulses = StreamController<AgentPulseFrame>.broadcast(sync: true);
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

  /// Every live activity pulse from now on (1.6): never journalled, so never resent.
  Stream<AgentPulseFrame> get pulses => _pulses.stream;

  /// A working tab says what it is doing right now (`agent.pulse`).
  AgentPulseFrame pulse(String agentId, PulseKind kind, String label, {int? progress}) {
    agent(agentId);
    final frame = AgentPulseFrame(agentId: agentId, kind: kind, label: label, progress: progress);
    _pulses.add(frame);
    return frame;
  }

  /// A finished run of the sysop's timer (1.15): the goal a schedule (or a trigger) started, its text framed as the box
  /// frames it, ended [quiet] (nothing new) or not, with [reply]. For the tests and `?demo=timers`.
  Goal addTimerRun({
    required String automationId,
    required String name,
    required int run,
    required String prompt,
    required DateTime at,
    String? reply,
    bool quiet = false,
    bool late = false,
    GoalSource source = GoalSource.schedule,
    GoalState state = GoalState.done,
    GoalErrorCode? errorCode,
    DateTime? errorUntil,
    String? notified,
  }) {
    final goal = Goal(
      goalId: 'g_run${++_ids}',
      text:
          '[automation $automationId (every 10 min, run $run, until ${at.add(const Duration(hours: 8)).toIso8601String()})]\n$prompt',
      source: source,
      automationId: automationId,
      automationName: name,
      automationRun: run,
      quiet: false,
      late: late ? true : null,
      state: GoalState.queued,
      createdAt: at,
    );
    final subject = EventSubject(goalId: goal.goalId);
    emit(
      EventData.goalCreated(goal),
      subject: subject,
      origin: const EventOrigin(source: OriginSource.sysop),
    );
    if (notified != null) {
      // A run that told you something: its notify step carries the sentence, as the box labels it.
      emit(
        EventData.goalStep(
          Step(
            stepId: '${goal.goalId}.1',
            goalId: goal.goalId,
            fn: 'notify',
            label: 'notified you: $notified',
            state: StepState.ok,
            at: at,
          ),
        ),
        subject: subject,
        origin: const EventOrigin(source: OriginSource.sysop),
      );
    }
    if (state == GoalState.running) {
      emit(
        EventData.goalStarted(GoalRef(goalId: goal.goalId)),
        subject: subject,
        origin: const EventOrigin(source: OriginSource.sysop),
      );
      return goal;
    }
    emit(
      EventData.goalEnded(
        GoalEnded(
          goalId: goal.goalId,
          state: state,
          reply: reply,
          quiet: quiet,
          errorCode: errorCode,
          errorUntil: errorUntil,
        ),
      ),
      subject: subject,
      origin: const EventOrigin(source: OriginSource.sysop),
      at: at, // a run's one time: the minute it ended, here the minute it ran
    );
    return goal;
  }

  /// A schedule's rows beside the design's goal (`?demo=rows`, the sysop gold work): a pulse that says the same each
  /// run (one row), a watch whose quiet runs end in news (a bell line under its row), two quiet schedules that share
  /// one line, a run of the pulse going now (Stop on its row), and a watch run that failed for quota.
  void addScheduleRowsGallery() {
    final now = _clock();
    DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
    for (var run = 1; run <= 3; run++) {
      addTimerRun(
        automationId: 'a4',
        name: 'Pulse',
        run: run,
        prompt: 'Say pulse ok.',
        at: ago(30 - run),
        reply: 'pulse ok',
      );
    }
    for (var run = 1; run <= 3; run++) {
      addTimerRun(
        automationId: 'a5',
        name: 'Watch',
        run: run,
        prompt: 'Watch the shop-api build and tell me only if it broke.',
        at: ago(29 - 2 * run),
        quiet: run < 3,
        reply: run < 3 ? 'Nothing new.' : 'The build broke.',
        notified: run < 3 ? null : 'The shop-api build broke: 3 tests fail in auth/retry_test.py.',
      );
    }
    addTimerRun(
      automationId: 'a5',
      name: 'Watch',
      run: 4,
      prompt: 'Watch the shop-api build and tell me only if it broke.',
      at: ago(19),
      state: GoalState.failed,
      reply: 'the brain exited with status 1: usage limit reached|1796700000',
      errorCode: GoalErrorCode.brainQuota,
      errorUntil: DateTime.utc(now.year, now.month, now.day, now.hour + 2),
    );
    for (final (id, name) in [('a6', 'Disk space'), ('a7', 'Deps audit')]) {
      for (var run = 1; run <= 2; run++) {
        addTimerRun(automationId: id, name: name, run: run, prompt: 'Check $name.', at: ago(28 - 3 * run), quiet: true);
      }
    }
    addTimerRun(
      automationId: 'a4',
      name: 'Pulse',
      run: 4,
      prompt: 'Say pulse ok.',
      at: ago(1),
      state: GoalState.running,
    );
  }

  /// How the sysop's failures read (`?demo=failures`, 1.17): a goal that did not finish, one that failed for quota
  /// until a time, and a later one that worked, so the quota failure reads in the past.
  void addFailureGallery() {
    final now = _clock();
    addGoalIn(
      'Create a schedule that watches the deploy',
      GoalState.failed,
      at: now.subtract(const Duration(minutes: 14)),
      reply: "I'll create the schedule now.",
      errorCode: GoalErrorCode.incomplete,
    );
    addGoalIn(
      'How is it going?',
      GoalState.failed,
      at: now.subtract(const Duration(minutes: 9)),
      reply: 'the brain exited with status 1: usage limit reached|1796700000',
      errorCode: GoalErrorCode.brainQuota,
      errorUntil: now.subtract(const Duration(minutes: 4)),
    );
    addGoalIn(
      'And now?',
      GoalState.done,
      at: now.subtract(const Duration(minutes: 3)),
      reply: 'Two agents work; nothing waits for you.',
    );
  }

  /// A schedule's morning beside the design's goal (`?demo=timers`): five quiet runs of a build watch, ten minutes
  /// apart, then one that found something.
  void addTimerRunGallery() {
    const prompt = 'Check the shop-api build and tell me only if it broke';
    final first = _clock().subtract(const Duration(minutes: 63));
    for (var run = 1; run <= 6; run++) {
      addTimerRun(
        automationId: 'a2',
        name: 'shop-api build watch',
        run: run,
        prompt: prompt,
        at: first.add(Duration(minutes: 10 * (run - 1))),
        quiet: run < 6,
        reply: run < 6
            ? 'Still green: 142 of 142.'
            : 'The build broke: 3 tests fail in auth/retry_test.py since 7f3c2e1.',
      );
    }
  }

  /// Goals a gallery leaves queued, which the demo's script does not answer.
  final Set<String> keptQueued = {};

  /// A goal someone typed at [at], left [state]: queued (behind the goal the sysop works on; the demo's script leaves
  /// it there), or ended failed (with the box's sentence as its reply and [errorCode], 1.16) or stopped.
  Goal addGoalIn(
    String text,
    GoalState state, {
    required DateTime at,
    String? reply,
    GoalErrorCode? errorCode,
    DateTime? errorUntil,
  }) {
    final goal = Goal(
      goalId: 'g_fake${++_ids}',
      text: text,
      source: GoalSource.app,
      state: GoalState.queued,
      createdAt: at,
    );
    final subject = EventSubject(goalId: goal.goalId);
    emit(
      EventData.goalCreated(goal),
      subject: subject,
      origin: const EventOrigin(source: OriginSource.app),
    );
    if (state == GoalState.queued) {
      keptQueued.add(goal.goalId);
    } else {
      emit(
        EventData.goalEnded(
          GoalEnded(goalId: goal.goalId, state: state, reply: reply, errorCode: errorCode, errorUntil: errorUntil),
        ),
        subject: subject,
        origin: const EventOrigin(source: OriginSource.sysop),
        at: at.add(const Duration(seconds: 20)),
      );
    }
    return goal;
  }

  /// How turns end, beside the design's goal (`?demo=ends`, G38): a goal lost when the sysop restarted, one stopped, a
  /// schedule's quiet runs and one late run with news, and a goal queued behind the design's.
  void addGoalEndsGallery() {
    final now = _clock();
    addGoalIn(
      'Rebase shop-api on main and run its tests',
      GoalState.failed,
      at: now.subtract(const Duration(minutes: 8)),
      reply: 'lost: the sysop restarted while this goal was in flight (goals in flight are not kept)',
      errorCode: GoalErrorCode.lost,
    );
    addGoalIn('Summarise what changed in auth today', GoalState.stopped, at: now.subtract(const Duration(minutes: 5)));
    addTimerRunGallery();
    addGoalIn('Then open a PR for the auth fix', GoalState.queued, at: now);
  }

  /// One tab in each state a card can show, and a waiting worktree in each state of its work, beside the design's
  /// (`?demo=states`, and the cards' goldens): starting, stuck, failed, idle with jobs left running, done in a
  /// worktree; work not committed, and a conflict with its base.
  void addStateGallery() {
    final folder = _snapshot.folders.first;
    final since = _clock().subtract(const Duration(minutes: 3));
    var index = _snapshot.agents.fold<int>(0, (m, a) => a.index > m ? a.index : m);
    Agent tab(String id, String title, AgentState state, {String? message, int? background, SessionContext? ctx}) =>
        Agent(
          agentId: id,
          index: ++index,
          title: title,
          kind: AgentKind.claude,
          state: state,
          message: message,
          background: background,
          cwd: folder.path,
          folderId: folder.folderId,
          context: ctx ?? SessionContext.ready,
          isActive: false,
          stateSince: since,
        );
    for (final a in [
      tab('tg1', 'Cache Warmup', AgentState.working, ctx: SessionContext.preparing),
      tab('tg2', 'Schema Migration', AgentState.stalled, message: 'alembic upgrade head'),
      tab('tg3', 'Deploy Preview', AgentState.error, message: 'podman build failed: no space left on device'),
      tab('tg4', 'Dev Server', AgentState.idle, message: 'Started the dev server on :5173.', background: 2),
    ]) {
      openTab(a);
    }
    for (final w in [
      Worktree(
        worktreeId: 'wt_docs-refresh',
        folderId: folder.folderId,
        branch: 'docs-refresh',
        base: 'main',
        ahead: 0,
        uncommitted: 3,
        canMerge: true,
        conflicts: 0,
        createdAt: since,
      ),
      Worktree(
        worktreeId: 'wt_rate-window',
        folderId: folder.folderId,
        branch: 'rate-window',
        base: 'main',
        ahead: 4,
        uncommitted: 0,
        canMerge: false,
        conflicts: 2,
        createdAt: since,
      ),
    ]) {
      emit(EventData.worktreeUpdated(w));
    }
  }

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
    DateTime? at,
  }) {
    final event = BoxEvent(
      seq: _snapshot.headSeq.next,
      ts: at ?? _clock(),
      subject: subject,
      origin: origin,
      data: data,
    );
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

  /// The box's people choose another theme family in the Studio or the cockpit (1.12): meta says it from now, and a
  /// `box.theme` tells the followers.
  BoxEvent setTheme(BoxTheme theme) {
    _meta = _meta.copyWith(theme: theme);
    return emit(EventData.boxTheme(BoxThemeChanged(theme: theme)));
  }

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
    // An agent's earlier turns stay in its scrollback, above what it shows now (a shell starts clean).
    final all = [if (a.kind != AgentKind.shell) ..._earlierTurns, ..._screenLines(a)];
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

  /// What an agent of the demo did before its current step: the terminal's scrollback.
  static const _earlierTurns = [
    '> look at how the client retries today and plan the change',
    '',
    "● I'll read the client and its tests first.",
    '',
    '● Search(pattern: "retry", path: "src")',
    '  ⎿ Found 4 files',
    '',
    '● Read(src/client.py)',
    '  ⎿ Read 212 lines',
    '',
    '● The retries sleep a fixed second and never give up. The plan:',
    '  1. exponential backoff with jitter',
    '  2. a cap on the delay and on the attempts',
    '  3. tests for both',
    '',
    '● Update(src/client.py)',
    '  ⎿ Updated src/client.py with 18 additions and 4 removals',
    '',
    '● Bash(git diff --stat)',
    '  ⎿ 2 files changed, 41 insertions(+), 6 deletions(-)',
    '',
  ];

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
      '  ⎿ ~/shop-api/README.md · https://swarmbox.dev/docs', // a path of the demo tree and a URL, to show the links
      '',
      '> ',
    ],
  };

  // ---- Deterministic commands (1.7): what the box does with no sysop, no goal ----

  /// Opens a tab (`POST /agents`): a shell or an agent, in [cwd] (the first folder's when absent). [newFolder] (1.18):
  /// [cwd] is made first, as the box makes it (folder_exists when it is there, nothing made when refused), and becomes
  /// a folder of the snapshot, a repository with [NewFolderRequest.gitInit].
  Agent createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
    NewFolderRequest? newFolder,
  }) {
    if (newFolder != null && (cwd == null || worktreeChoice != null)) {
      throw FakeBoxRefusal('bad_body', 'new_folder needs cwd, not worktree_choice');
    }
    final agentKind = switch (kind) {
      'shell' => AgentKind.shell,
      'claude' => AgentKind.claude,
      'codex' => AgentKind.codex,
      'opencode' => AgentKind.opencode,
      'agy' => AgentKind.agy,
      'agent' => AgentKind.claude,
      _ => throw FakeBoxRefusal('bad_body', 'no such kind: $kind'),
    };
    var at = cwd;
    if (newFolder != null) {
      final made = _makeFolder(cwd!, gitInit: newFolder.gitInit);
      emit(EventData.folderUpdated(made));
      at = made.path;
    }
    final folder = at == null
        ? _snapshot.folders.firstOrNull
        : _snapshot.folders.where((f) => f.path == at).firstOrNull ?? _snapshot.folders.firstOrNull;
    // As the box: with no choice made and the box set to ask, an agent where one already works in the main checkout
    // is refused, for the person to choose.
    if (agentKind != AgentKind.shell &&
        worktreeChoice == null &&
        folder != null &&
        folder.git &&
        boxSettings().worktreeMode == WorktreeMode.ask &&
        _snapshot.agents.any((a) => a.folderId == folder.folderId && a.kind != AgentKind.shell && a.worktree == null)) {
      throw FakeBoxRefusal(
        'worktree_collision',
        '${folder.name} already has an active agent on ${folder.branch ?? 'main'}',
      );
    }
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
      cwd: at ?? folder?.path ?? '~',
      folderId: folder?.folderId ?? 'f_demo',
      isActive: false,
      stateSince: _clock(),
    );
    openTab(agent);
    return agent;
  }

  /// Closes a tab (`POST /agents/{id}/close`): a pinned agent (or one closed with `park: true`) is parked, to wake
  /// later, unless [dropPin] or `park: false`. `park` and `dropPin` together are refused (`bad_body`).
  BoxEvent closeAgent(String agentId, {bool? dropPin, bool? park}) {
    if (dropPin != null && park != null) {
      throw FakeBoxRefusal('bad_body', 'park and drop_pin say opposite things');
    }
    final a = agent(agentId);
    final closed = closeTab(agentId);
    if (a.kind == AgentKind.shell || dropPin == true || park == false) return closed;
    final pinId = a.pinId ?? (park == true ? 'p_${(++_ids).toRadixString(16).padLeft(6, '0')}' : null);
    if (pinId == null) return closed;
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
    final w = _snapshot.worktrees.where((w) => w.worktreeId == worktreeId).firstOrNull;
    if (w == null) return _mergeTabWorktree(worktreeId, clean: clean ?? false);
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
    // A tab still on its branch keeps seeing it, landed; [clean] removes it and closes those tabs too.
    _landed.add(worktreeId);
    if (clean ?? false) {
      _removedWorktrees.add(worktreeId);
      for (final a in [..._snapshot.agents.where((a) => a.folderId == w.folderId)]) {
        if (a.worktree?.branch == w.branch) closeTab(a.agentId);
      }
    }
    return MergeWorktreeResult(serverTime: _clock(), seq: _snapshot.headSeq, ok: true, merged: true, conflict: false);
  }

  /// Merges a worktree a tab works in (not one of the snapshot's): a conflict when its story has one; else its commits
  /// land in the base (the repository's ahead grows), and [clean] removes it and closes its tabs.
  MergeWorktreeResult _mergeTabWorktree(String worktreeId, {required bool clean}) {
    final w = _worktree(worktreeId);
    if (!w.canMerge) {
      return MergeWorktreeResult(
        serverTime: _clock(),
        seq: _snapshot.headSeq,
        ok: false,
        merged: false,
        conflict: true,
        files: w.story.conflictFiles,
        message: '${w.story.conflictFiles.length} file(s) conflict with ${w.base}',
      );
    }
    final commits = w.ahead;
    _landed.add(w.id);
    final folder = _snapshot.folders.where((f) => f.folderId == w.folder.folderId).firstOrNull;
    if (folder != null && commits > 0) {
      emit(
        EventData.folderUpdated(folder.copyWith(ahead: (folder.ahead ?? 0) + commits)),
        origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
      );
    }
    if (clean) {
      _removedWorktrees.add(w.id);
      for (final a in [..._snapshot.agents.where((a) => a.folderId == w.folder.folderId)]) {
        if (a.worktree?.branch == w.branch) closeTab(a.agentId);
      }
    }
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

  // ---- The reads of 1.9 (04 §4.7): files, previews, usage, worktree detail; and push, sync, remove ----

  /// The pushes of each repository's main checkout, by folder id.
  final Map<String, _DemoPush> _pushes = {};

  /// The worktrees' behind after a sync, by worktree id.
  final Map<String, int> _synced = {};
  final Map<String, int> _mergeCommits = {};
  final Map<String, int> _committedUncommitted = {};
  final Map<String, Timer> _queuedMerges = {};
  final Set<String> _removedWorktrees = {};

  /// Tab worktrees merged into their base: nothing ahead any more.
  final Set<String> _landed = {};
  List<Preview>? _previews;
  var _closed = false;

  /// What a path points at (`GET /files/stat`): `~/…` or `/tmp/…`, a relative one against [cwd] (an agent's folder),
  /// and a `:12`, `:12:3` or `#L12-L30` suffix read as its line when the path itself is not there.
  FileStat fileStat(String path, {String? cwd}) {
    final String resolved;
    int? line, endLine, col;
    try {
      resolved = _resolve(path, cwd: cwd);
      _kindOf(resolved);
    } on FakeBoxRefusal catch (r) {
      final m = _lineSuffix.firstMatch(path);
      if (r.error.code != 'not_found' || m == null) rethrow;
      line = int.parse(m.group(2) ?? m.group(4)!);
      col = m.group(3) == null ? null : int.parse(m.group(3)!);
      endLine = m.group(5) == null ? null : int.parse(m.group(5)!);
      final s = fileStat(m.group(1)!, cwd: cwd);
      return s.copyWith(line: line, endLine: endLine, col: col);
    }
    final kind = _kindOf(resolved);
    final name = resolved.split('/').last;
    final (category, mime) = _typeOf(resolved, kind);
    return FileStat(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      path: resolved,
      name: name,
      dir: kind == FileKind.dir ? resolved : resolved.substring(0, resolved.lastIndexOf('/')),
      kind: kind,
      category: category,
      mime: mime,
      size: kind == FileKind.dir ? 0 : _fileAt(resolved)!.bytes.length,
      mtime: _mtimeOf(resolved),
    );
  }

  /// A folder's entries (`GET /files/list`): folders first, then by name.
  FileList fileList(String path) {
    final resolved = _resolve(path);
    if (_kindOf(resolved) != FileKind.dir) throw FakeBoxRefusal('not_a_directory', '$resolved is not a folder');
    final entries =
        [
          for (final name in _childrenOf(resolved))
            // Logins and keys are left out, as the box leaves them out.
            if (!_restricted.contains(resolved == '/' ? '/$name' : '$resolved/$name'))
              () {
                final p = resolved == '/' ? '/$name' : '$resolved/$name';
                final kind = _kindOf(p);
                final (category, _) = _typeOf(p, kind);
                return FileEntry(
                  name: name,
                  path: p,
                  kind: kind,
                  category: category,
                  size: kind == FileKind.dir ? 0 : _fileAt(p)!.bytes.length,
                  mtime: _mtimeOf(p),
                );
              }(),
        ]..sort((a, b) {
          final dirs = (a.kind == FileKind.dir ? 0 : 1).compareTo(b.kind == FileKind.dir ? 0 : 1);
          return dirs != 0 ? dirs : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
    return FileList(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      path: resolved,
      entries: entries,
      truncated: false,
      omitted: 0,
      omittedAtLeast: false,
    );
  }

  /// A text file's first [max] bytes (`GET /files/read`): 256 KiB when absent, 2 MiB at most.
  FileText fileRead(String path, {int? max}) {
    final resolved = _resolve(path);
    final file = _kindOf(resolved) == FileKind.file
        ? _fileAt(resolved)!
        : throw FakeBoxRefusal('not_a_file', '$resolved is a folder');
    if (file.text == null) throw FakeBoxRefusal('not_text', '$resolved is not text');
    final bytes = file.bytes;
    final cap = (max ?? 256 * 1024).clamp(1, 2 * 1024 * 1024);
    final cut = bytes.length > cap;
    final (category, mime) = _typeOf(resolved, FileKind.file);
    return FileText(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      path: resolved,
      name: resolved.split('/').last,
      category: category,
      mime: mime,
      size: bytes.length,
      mtime: _mtimeOf(resolved),
      text: utf8.decode(cut ? bytes.sublist(0, cap) : bytes, allowMalformed: true),
      truncated: cut,
      encoding: TextEncoding.utf8,
    );
  }

  /// A file's bytes and MIME type (`GET /files/raw`); over 20 MiB is `too_large`.
  ({Uint8List bytes, String mime}) fileRaw(String path) {
    final resolved = _resolve(path);
    if (_kindOf(resolved) != FileKind.file) throw FakeBoxRefusal('not_a_file', '$resolved is a folder');
    final bytes = _fileAt(resolved)!.bytes;
    if (bytes.length > 20 * 1024 * 1024) throw FakeBoxRefusal('too_large', '$resolved is over 20 MiB');
    return (bytes: bytes, mime: _typeOf(resolved, FileKind.file).$2);
  }

  /// Whether [previews] lists its three dev servers, or none (an empty list: `?demo=empty`, the tests of it).
  bool hasPreviews = true;

  /// The dev servers (`GET /previews`): one shared and up, one shared and down, one only detected; none without
  /// [hasPreviews]. Stateful once shared, removed or pruned (1.10).
  PreviewList previews() {
    if (!hasPreviews) {
      return PreviewList(serverTime: _clock(), seq: _snapshot.headSeq, previews: const []);
    }
    return PreviewList(serverTime: _clock(), seq: _snapshot.headSeq, previews: List.unmodifiable(_previewEntries()));
  }

  List<Preview> _previewEntries() {
    if (_previews case final existing?) return existing;
    final json = example('preview-list/shared-and-detected.json');
    final shift = _clock().difference(DateTime.parse(json['server_time']! as String));
    final list = PreviewList.fromJson(_shifted(json, shift)! as Map<String, Object?>);
    return _previews = [...list.previews];
  }

  /// Whether [usage] reads its ledger of 40 days, or an empty one (nothing ran yet: `?demo=empty`, the tests of it).
  bool hasUsage = true;

  /// What the agents spent in [period] (`GET /usage`), from a ledger of 40 days that is the same at each reload; all
  /// zeros without [hasUsage].
  UsageReport usage({UsagePeriod period = UsagePeriod.week}) {
    if (period == UsagePeriod.unknown) throw FakeBoxRefusal('bad_request', 'period is 24h, 7d, 30d or all');
    return _usageReport(_clock(), _snapshot.headSeq, period, ledger: hasUsage);
  }

  /// A worktree in full (`GET /worktrees/{id}`): one of the snapshot's, or one a tab works in (`wt_<branch>`).
  WorktreeDetail worktreeDetail(String worktreeId) {
    final w = _worktree(worktreeId);
    _settlePush(w.folder.folderId);
    final folder = _snapshot.folders.firstWhere((f) => f.folderId == w.folder.folderId);
    final story = _landed.contains(w.id) ? const _DemoBranch(commits: [], files: []) : w.story;
    final files = [
      for (final f in story.files)
        ChangedFile(
          path: f.$1,
          status: f.$2,
          added: '\n${f.$3}'.split('\n+').length - 1,
          deleted: '\n${f.$3}'.split('\n-').length - 1,
        ),
    ];
    final now = _clock();
    return WorktreeDetail(
      serverTime: now,
      seq: _snapshot.headSeq,
      worktreeId: w.id,
      folderId: folder.folderId,
      path: '${folder.path}/.worktrees/${w.branch}',
      branch: w.branch,
      base: w.base,
      head: story.commits.isEmpty ? '0c1d2e3' : story.commits.first.$1,
      ahead: w.ahead,
      behind: w.behind,
      uncommitted: w.uncommitted,
      canMerge: w.canMerge,
      landed: w.ahead == 0,
      conflictFiles: w.canMerge ? const [] : story.conflictFiles,
      commits: [
        for (final c in story.commits)
          WorktreeCommit(sha: c.$1, subject: c.$2, author: 'Ada Example', time: now.subtract(c.$3)),
      ],
      diffstat: DiffStat(
        files: files.length,
        insertions: files.fold(0, (s, f) => s + f.added),
        deletions: files.fold(0, (s, f) => s + f.deleted),
      ),
      files: files,
      main: MainCheckout(
        branch: folder.branch,
        uncommitted: folder.uncommitted ?? 0,
        upstream: folder.upstream,
        ahead: folder.ahead ?? 0,
        behind: folder.behind ?? 0,
        push: _pushJob(folder.folderId),
      ),
    );
  }

  /// A worktree's unified diff against its base (`GET /worktrees/{id}/diff`), of [file] or of all.
  WorktreeDiff worktreeDiff(String worktreeId, {String? file}) {
    final w = _worktree(worktreeId);
    final files = [
      if (!_landed.contains(w.id))
        for (final f in w.story.files)
          if (file == null || f.$1 == file) f,
    ];
    if (file != null && files.isEmpty) throw FakeBoxRefusal('not_found', '$file did not change');
    final text = StringBuffer();
    for (final (path, status, hunks) in files) {
      final added = status == FileChange.added;
      text.writeln('diff --git a/$path b/$path');
      if (added) text.writeln('new file mode 100644');
      text.writeln('index ${added ? '0000000' : '1a2b3c4'}..5d6e7f8${added ? '' : ' 100644'}');
      if (hunks.isEmpty) {
        text.writeln('Binary files ${added ? '/dev/null' : 'a/$path'} and b/$path differ');
        continue;
      }
      text
        ..writeln(added ? '--- /dev/null' : '--- a/$path')
        ..writeln('+++ b/$path')
        ..write(hunks);
    }
    return WorktreeDiff(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      worktreeId: w.id,
      base: w.base,
      branch: w.branch,
      file: file,
      text: text.toString(),
      truncated: false,
    );
  }

  /// Pushes the main checkout of the worktree's repository (`POST /worktrees/{id}/push`): the hook runs, then the send;
  /// the detail's `main.push` follows it, and the repository's ahead is 0 once it is pushed.
  PushStarted pushWorktree(String worktreeId) => _startPush(_worktree(worktreeId).folder);

  PushStarted _startPush(Folder folder) {
    final running = _pushes[folder.folderId];
    if (running != null && _clock().difference(running.at) < _pushTime) {
      throw FakeBoxRefusal('push_running', 'a push of ${folder.name} is running');
    }
    if ((folder.uncommitted ?? 0) > 0) {
      throw FakeBoxRefusal('dirty_base', '${folder.name} has ${folder.uncommitted} uncommitted changes');
    }
    final branch = folder.branch ?? (throw FakeBoxRefusal('detached_head', '${folder.name} is on a detached HEAD'));
    final upstream = folder.upstream ?? (throw FakeBoxRefusal('no_remote', '${folder.name} has no upstream'));
    _pushes[folder.folderId] = _DemoPush(
      jobId: 'push_${folder.name}_${_clock().millisecondsSinceEpoch ~/ 1000}',
      branch: branch,
      upstream: upstream,
      at: _clock(),
      commits: folder.ahead ?? 0,
    );
    return PushStarted(serverTime: _clock(), seq: _snapshot.headSeq, ok: true, job: _pushJob(folder.folderId)!);
  }

  /// Brings the base's new commits into a worktree (`POST /worktrees/{id}/sync`), by a merge or a [rebase]; a conflict
  /// is aborted and answered with its files.
  SyncWorktreeResult syncWorktree(String worktreeId, {bool rebase = false}) {
    final w = _worktree(worktreeId);
    if (w.uncommitted > 0) throw FakeBoxRefusal('dirty_worktree', '${w.branch} has uncommitted changes');
    final mode = rebase ? SyncMode.rebase : SyncMode.merge;
    if (w.story.conflictFiles.isNotEmpty && w.behind > 0) {
      return SyncWorktreeResult(
        serverTime: _clock(),
        seq: _snapshot.headSeq,
        ok: false,
        synced: false,
        conflict: true,
        mode: mode,
        files: w.story.conflictFiles,
        ahead: w.ahead,
        behind: w.behind,
        message: 'sync (${mode.name}) conflict with ${w.base} in: ${w.story.conflictFiles.join(', ')}',
      );
    }
    // A merge of new commits adds its merge commit; a worktree of the snapshot carries it in its record.
    final merged = w.behind > 0 && !rebase;
    _synced[w.id] = 0;
    final live = w.live;
    if (live != null) {
      emit(
        EventData.worktreeUpdated(live.copyWith(ahead: live.ahead + (merged ? 1 : 0))),
        origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
      );
    } else if (merged) {
      _mergeCommits[w.id] = (_mergeCommits[w.id] ?? 0) + 1;
    }
    final after = _worktree(w.id);
    return SyncWorktreeResult(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      ok: true,
      synced: true,
      conflict: false,
      mode: mode,
      ahead: after.ahead,
      behind: 0,
    );
  }

  /// Deletes a worktree and its branch (`POST /worktrees/{id}/remove`); without [force], one with uncommitted changes
  /// or unmerged commits is refused. A tab working in it closes.
  void removeWorktree(String worktreeId, {bool force = false}) {
    final w = _worktree(worktreeId);
    if (!force && w.uncommitted > 0) {
      throw FakeBoxRefusal('dirty_worktree', '${w.branch} has ${w.uncommitted} uncommitted changes');
    }
    if (!force && w.ahead > 0) throw FakeBoxRefusal('unmerged_commits', '${w.branch} has ${w.ahead} unmerged commits');
    _removedWorktrees.add(w.id);
    for (final a in [..._snapshot.agents.where((a) => a.folderId == w.folder.folderId)]) {
      if (a.worktree?.branch == w.branch) closeTab(a.agentId);
    }
    if (w.live != null) {
      emit(
        EventData.worktreeRemoved(WorktreeRef(worktreeId: w.id)),
        origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
      );
    }
  }

  // ---- The writes of 1.10 (04 §4.8): previews, parked, worktree commit/resolve, repo main/merge-all ----

  /// Shares a detected dev server (`POST /previews/{port}/share`): moves it to Shared with a public URL.
  PreviewShareResult sharePreview(int port) {
    if (port < 1 || port > 65535) throw FakeBoxRefusal('bad_port', 'port must be an integer from 1 to 65535');
    if (port == 7681) throw FakeBoxRefusal('preview_refused', 'cannot share the box web port');
    final list = _previewEntries();
    final idx = list.indexWhere((e) => e.port == port);
    final urls = PreviewUrls(public: ['https://$port-devbox.example.dev/'], local: ['http://127.0.0.1:$port/']);
    final Preview updated;
    if (idx >= 0) {
      final cur = list[idx];
      updated = cur.copyWith(shared: true, urls: urls, addedAt: cur.addedAt ?? _clock());
      list[idx] = updated;
    } else {
      updated = Preview(port: port, shared: true, state: PreviewState.up, urls: urls, addedAt: _clock());
      list.add(updated);
    }
    return PreviewShareResult(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      ok: true,
      port: port,
      name: updated.name,
      urls: updated.urls,
    );
  }

  /// Stops sharing a port (`DELETE /previews/{port}`): refuses a live port without [confirm]; drops a down one, or
  /// returns a live one to Detected.
  PreviewRemoveResult removePreview(int port, {bool confirm = false}) {
    if (port < 1 || port > 65535) throw FakeBoxRefusal('bad_port', 'port must be an integer from 1 to 65535');
    final list = _previewEntries();
    final idx = list.indexWhere((e) => e.port == port && e.shared);
    if (idx < 0) throw FakeBoxRefusal('not_shared', 'port $port is not shared');
    final entry = list[idx];
    if ((entry.state == PreviewState.up || entry.state == PreviewState.listening) && !confirm) {
      throw FakeBoxRefusal(
        'confirm_required',
        'port $port is still ${entry.state.name}; pass confirm: true to stop sharing it',
        details: {'state': entry.state.name},
      );
    }
    if (entry.state == PreviewState.down) {
      list.removeAt(idx);
    } else {
      list[idx] = entry.copyWith(
        shared: false,
        addedAt: null,
        urls: PreviewUrls(public: const [], local: entry.urls.local),
      );
    }
    return PreviewRemoveResult(serverTime: _clock(), seq: _snapshot.headSeq, ok: true, removed: [port]);
  }

  /// Stops sharing every down port (`POST /previews/prune`).
  PreviewRemoveResult prunePreviews() {
    final list = _previewEntries();
    final removed = <int>[];
    list.removeWhere((e) {
      if (e.shared && e.state == PreviewState.down) {
        removed.add(e.port);
        return true;
      }
      return false;
    });
    return PreviewRemoveResult(serverTime: _clock(), seq: _snapshot.headSeq, ok: true, removed: removed);
  }

  /// The box's settings (`GET /box/settings`, 1.12): the contract's example box, its interface left to each device.
  BoxSettings boxSettings() {
    // The demo's agents are all installed (its cards show each of them), the example's two first.
    final s = _boxSettings ??= () {
      final ex = BoxSettings.fromJson(example('box-settings/a-box-in-portuguese.json'));
      return ex.copyWith(
        uiLanguage: UiLanguage.auto,
        agents: [
          ...ex.agents,
          for (final (id, name) in const [('agy', 'Antigravity'), ('opencode', 'OpenCode')])
            if (!ex.agents.any((a) => a.id == id)) BoxAgent(id: id, name: name),
        ],
      );
    }();
    // the facts say the version the box's meta does
    return s.copyWith(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      facts: s.facts.copyWith(version: _meta.boxVersion),
    );
  }

  BoxSettings? _boxSettings;

  /// Changes some of the box's settings (`PATCH /box/settings`, 1.12) and answers them as they are after it.
  BoxSettings updateBoxSettings(UpdateBoxSettingsRequest r) {
    final cur = boxSettings();
    final unknownValue =
        r.agentLanguage == UiLanguage.unknown ||
        r.uiLanguage == UiLanguage.unknown ||
        r.worktreeMode == WorktreeMode.unknown;
    if (r == const UpdateBoxSettingsRequest() || unknownValue) {
      throw FakeBoxRefusal(
        'bad_body',
        'box settings take some of agent_language, ui_language, default_agent, worktree_mode',
      );
    }
    final agent = r.defaultAgent;
    if (agent != null && !cur.agents.any((a) => a.id == agent)) {
      throw FakeBoxRefusal('unknown_agent', '$agent is not an agent installed in this box');
    }
    _boxSettings = cur.copyWith(
      agentLanguage: r.agentLanguage ?? cur.agentLanguage,
      uiLanguage: r.uiLanguage ?? cur.uiLanguage,
      worktreeMode: r.worktreeMode ?? cur.worktreeMode,
      defaultAgent: agent ?? cur.defaultAgent,
      agents: agent == null
          ? cur.agents
          : [...cur.agents.where((a) => a.id == agent), ...cur.agents.where((a) => a.id != agent)],
    );
    return boxSettings();
  }

  /// Renames a parked session (`PATCH /parked/{pin_id}`): 1 to 60 characters.
  BoxEvent renameParked(String pinId, String title) {
    final p = _snapshot.parked.firstWhere(
      (p) => p.pinId == pinId,
      orElse: () => throw FakeBoxRefusal('no_such_pin', 'no parked session $pinId'),
    );
    final t = title.trim();
    if (t.isEmpty || t.length > 60) throw FakeBoxRefusal('bad_body', 'a title of 1 to 60 characters');
    return emit(
      EventData.parkedUpdated(p.copyWith(title: t)),
      origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
    );
  }

  /// Forgets a parked session (`DELETE /parked/{pin_id}`): requires [confirm].
  BoxEvent forgetParked(String pinId, {bool confirm = true}) {
    if (!confirm) throw FakeBoxRefusal('confirm_required', 'forgetting a parked session requires confirm: true');
    if (!_snapshot.parked.any((p) => p.pinId == pinId)) {
      throw FakeBoxRefusal('no_such_pin', 'no parked session $pinId');
    }
    return emit(
      EventData.parkedRemoved(ParkedRef(pinId: pinId)),
      origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
    );
  }

  /// Asks a worktree's live agent to commit (`POST /worktrees/{id}/commit`); with [thenMerge], queues a merge that
  /// lands after [commitMergeDelay].
  WorktreeAgentResult commitWorktree(String worktreeId, {bool thenMerge = false, bool? squash, bool? clean}) {
    final w = _worktree(worktreeId);
    final a = _worktreeAgent(w);
    if (a == null) throw FakeBoxRefusal('no_worktree_agent', 'no live agent tab in this worktree; open one first');
    if (w.uncommitted == 0) {
      throw FakeBoxRefusal('nothing_to_commit', 'no uncommitted changes to commit in this worktree');
    }
    setStatus(a.agentId, AgentState.working, message: thenMerge ? 'committing changes, then merging…' : 'committing…');
    if (thenMerge) {
      _queuedMerges.remove(w.id)?.cancel();
      _queuedMerges[w.id] = Timer(commitMergeDelay, () {
        _queuedMerges.remove(w.id);
        if (_closed) return;
        _committedUncommitted[w.id] = 0;
        _removedWorktrees.add(w.id);
        if (w.live != null) {
          emit(
            EventData.worktreeRemoved(WorktreeRef(worktreeId: w.id)),
            origin: const EventOrigin(source: OriginSource.box),
          );
        }
        final folder = _snapshot.folders.where((f) => f.folderId == w.folder.folderId).firstOrNull;
        if (folder != null) {
          emit(
            EventData.folderUpdated(folder.copyWith(ahead: (folder.ahead ?? 0) + 1)),
            origin: const EventOrigin(source: OriginSource.box),
          );
        }
        if (_snapshot.agents.any((t) => t.agentId == a.agentId)) {
          if (clean == true) {
            closeTab(a.agentId);
          } else {
            setStatus(a.agentId, AgentState.done, message: 'committed and merged into ${w.base}');
          }
        }
      });
    } else {
      _committedUncommitted[w.id] = 0;
      _mergeCommits[w.id] = (_mergeCommits[w.id] ?? 0) + 1;
    }
    return WorktreeAgentResult(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      ok: true,
      agentId: a.agentId,
      queued: thenMerge,
    );
  }

  /// Asks a worktree's live agent to resolve its conflict (`POST /worktrees/{id}/resolve`).
  WorktreeAgentResult resolveWorktree(String worktreeId) {
    final w = _worktree(worktreeId);
    final a = _worktreeAgent(w);
    if (a == null) throw FakeBoxRefusal('no_worktree_agent', 'no live agent tab in this worktree; open one first');
    if (w.uncommitted > 0) {
      throw FakeBoxRefusal(
        'dirty_worktree',
        'worktree has uncommitted changes; commit or stash them first',
        details: {'uncommitted_count': w.uncommitted},
      );
    }
    if (w.canMerge && w.story.conflictFiles.isEmpty) {
      throw FakeBoxRefusal('nothing_to_resolve', 'this worktree has no conflict with its base');
    }
    setStatus(a.agentId, AgentState.working, message: 'resolving conflict with ${w.base}…');
    return WorktreeAgentResult(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      ok: true,
      agentId: a.agentId,
      queued: false,
    );
  }

  /// Cancels a merge queued after a commit (`DELETE /worktrees/{id}/queued-merge`).
  WorktreeAgentResult cancelQueuedMerge(String worktreeId) {
    final w = _worktree(worktreeId);
    _queuedMerges.remove(w.id)?.cancel();
    return WorktreeAgentResult(serverTime: _clock(), seq: _snapshot.headSeq, ok: true, queued: false);
  }

  /// Runs an action on a repository's main checkout (`POST /repos/{repo}/main`). Returns the [PushStarted] for `push`,
  /// null for the other actions (verify and verify_and_push also run a fake push job with phases on `main.push`).
  PushStarted? repoMainAction(String repoId, RepoMainAction action, {bool? confirm}) {
    if (action == RepoMainAction.unknown) throw FakeBoxRefusal('bad_body', 'unknown main action');
    if (action.destructive && confirm != true) {
      throw FakeBoxRefusal('confirm_required', 'confirm: true is required to undo the last merge');
    }
    final folder = _folder(repoId);
    switch (action) {
      case RepoMainAction.push:
        return _startPush(folder);
      case RepoMainAction.verify:
      case RepoMainAction.verifyAndPush:
        _startPush(folder);
        return null;
      case RepoMainAction.commit:
        final mainAgent = _mainAgent(folder);
        if (mainAgent == null) throw FakeBoxRefusal('no_main_agent', 'no active agent terminal on main');
        setStatus(mainAgent.agentId, AgentState.working, message: 'committing changes on ${folder.branch ?? 'main'}…');
        emit(
          EventData.folderUpdated(folder.copyWith(uncommitted: 0, ahead: (folder.ahead ?? 0) + 1)),
          origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
        );
        return null;
      case RepoMainAction.fixPush:
        final mainAgent = _mainAgent(folder);
        if (mainAgent == null) throw FakeBoxRefusal('no_main_agent', 'no active agent terminal on main');
        setStatus(mainAgent.agentId, AgentState.working, message: 'fixing failed push on ${folder.branch ?? 'main'}…');
        return null;
      case RepoMainAction.undoMerge:
        if ((folder.uncommitted ?? 0) > 0) {
          throw FakeBoxRefusal('dirty_base', '${folder.name} has ${folder.uncommitted} uncommitted changes');
        }
        if ((folder.ahead ?? 0) == 0) {
          throw FakeBoxRefusal('nothing_to_undo', 'no merge commit to undo on ${folder.name}');
        }
        emit(
          EventData.folderUpdated(folder.copyWith(ahead: (folder.ahead ?? 1) - 1)),
          origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
        );
        return null;
      case RepoMainAction.unknown:
        throw FakeBoxRefusal('bad_body', 'unknown main action');
    }
  }

  /// Merges every worktree of [repoId] that can be (`POST /repos/{repo}/merge-all`): requires [confirm].
  MergeAllResult mergeAllWorktrees(String repoId, {bool confirm = true, bool? squash, bool? clean}) {
    if (!confirm) throw FakeBoxRefusal('confirm_required', 'confirm: true is required to merge all worktrees');
    final folder = _folder(repoId);
    if ((folder.uncommitted ?? 0) > 0) {
      throw FakeBoxRefusal('dirty_base', 'the main checkout has ${folder.uncommitted} uncommitted change(s)');
    }
    final merged = <MergeAllEntry>[];
    final queued = <MergeAllEntry>[];
    final refused = <MergeAllEntry>[];
    var addedAhead = 0;
    for (final w in _worktrees().where((w) => w.folder.folderId == folder.folderId)) {
      if (!w.canMerge) {
        refused.add(
          MergeAllEntry(
            worktreeId: w.id,
            branch: w.branch,
            reason: MergeAllReason.conflict,
            message: 'conflicts with ${w.base} in ${w.story.conflictFiles.join(', ')}',
          ),
        );
      } else if (w.uncommitted > 0) {
        if (_worktreeAgent(w) != null) {
          commitWorktree(w.id, thenMerge: true, squash: squash, clean: clean);
          queued.add(MergeAllEntry(worktreeId: w.id, branch: w.branch, reason: MergeAllReason.waitsForCommit));
        } else {
          refused.add(MergeAllEntry(worktreeId: w.id, branch: w.branch, reason: MergeAllReason.uncommitted));
        }
      } else if (w.ahead == 0) {
        refused.add(MergeAllEntry(worktreeId: w.id, branch: w.branch, reason: MergeAllReason.nothingToMerge));
      } else {
        _removedWorktrees.add(w.id);
        if (w.live != null) {
          emit(
            EventData.worktreeRemoved(WorktreeRef(worktreeId: w.id)),
            origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
          );
        }
        addedAhead += 1;
        merged.add(MergeAllEntry(worktreeId: w.id, branch: w.branch));
      }
    }
    if (addedAhead > 0) {
      final current = _folder(repoId);
      emit(
        EventData.folderUpdated(current.copyWith(ahead: (current.ahead ?? 0) + addedAhead)),
        origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
      );
    }
    return MergeAllResult(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      ok: true,
      merged: merged,
      queued: queued,
      refused: refused,
    );
  }

  Folder _folder(String repoId) => _snapshot.folders.firstWhere(
    (f) => f.folderId == repoId && f.git,
    orElse: () => throw FakeBoxRefusal('no_such_repo', 'no repository $repoId'),
  );

  Agent? _worktreeAgent(_DemoWorktree w) => _snapshot.agents
      .where((a) => a.folderId == w.folder.folderId && a.worktree?.branch == w.branch && a.kind != AgentKind.shell)
      .firstOrNull;

  Agent? _mainAgent(Folder folder) => _snapshot.agents
      .where((a) => a.folderId == folder.folderId && a.worktree == null && a.kind != AgentKind.shell)
      .firstOrNull;

  static final _lineSuffix = RegExp(r'^(.+?)(?::(\d+)(?::(\d+))?|#L(\d+)(?:-L(\d+))?)$');
  static final _worktreePath = RegExp(r'^(~/[^/]+)/\.worktrees/([^/]+)(/.*)?$');

  /// [path] made whole (relative to [cwd], `.` and `..` read), or refused as the box's `allowedRoots` would.
  String _resolve(String path, {String? cwd}) {
    if (path.trim().isEmpty) throw FakeBoxRefusal('missing_path', 'a path');
    final whole = path.startsWith('~') || path.startsWith('/') ? path : '${cwd ?? '~'}/$path';
    final absolute = whole.startsWith('/');
    final parts = <String>[];
    for (final seg in whole.split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (parts.length <= (absolute ? 0 : 1)) throw FakeBoxRefusal('outside_root', '$path is outside the box');
        parts.removeLast();
        continue;
      }
      parts.add(seg);
    }
    final out = absolute ? '/${parts.join('/')}' : parts.join('/');
    final inRoot = out == '~' || out.startsWith('~/') || out == '/tmp' || out.startsWith('/tmp/');
    if (!inRoot) throw FakeBoxRefusal('outside_root', '$out is outside the home and /tmp');
    if (_restricted.any((r) => out == r || out.startsWith('$r/'))) {
      throw FakeBoxRefusal('restricted_path', '$out is never served');
    }
    return out;
  }

  /// The folders a new session made (1.18), empty but there; with git init, its `.git` too.
  final Set<String> _madeFolders = {};

  /// Makes [path] for a new session, as new-folder.mjs does: refused when it is there, else it and its `.git`.
  Folder _makeFolder(String path, {required bool gitInit}) {
    final resolved = _resolve(path);
    final there = _fileAt(resolved) != null || _madeFolders.contains(resolved) || _childrenOf(resolved).isNotEmpty;
    if (there || resolved == '~' || resolved == '/tmp') {
      throw FakeBoxRefusal('folder_exists', 'already there: $resolved');
    }
    _madeFolders.add(resolved);
    if (gitInit) _madeFolders.add('$resolved/.git');
    // Opaque and stable for a path, as the box's are: two 32-bit polynomial hashes of it, in hex (exact on the web too:
    // every product stays under 2^53).
    var h1 = 7, h2 = 11;
    for (final unit in resolved.codeUnits) {
      h1 = (h1 * 31 + unit) % 4294967291;
      h2 = (h2 * 131 + unit) % 4294967279;
    }
    final id = 'f_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
    return Folder(
      folderId: id,
      name: resolved.split('/').last,
      path: resolved,
      git: gitInit,
      branch: gitInit ? 'main' : null,
    );
  }

  /// The worktree roots of the demo's repositories: `~/shop-api/.worktrees/retry-jitter` → `~/shop-api`.
  Map<String, String> get _worktreeRoots => {
    for (final w in _worktrees()) '${w.folder.path}/.worktrees/${w.branch}': w.folder.path,
  };

  /// Where [path]'s content is in the tree: a worktree shows its repository's files.
  String _contentOf(String path) {
    final m = _worktreePath.firstMatch(path);
    if (m == null || !_worktreeRoots.containsKey('${m.group(1)}/.worktrees/${m.group(2)}')) return path;
    return '${m.group(1)}${m.group(3) ?? ''}';
  }

  _DemoFile? _fileAt(String path) => _demoTree[_contentOf(path)];

  List<String> _childrenOf(String dir) {
    final key = _contentOf(dir);
    final names = <String>{
      for (final p in _demoTree.keys)
        if (p.startsWith('$key/')) p.substring(key.length + 1).split('/').first,
      for (final root in _worktreeRoots.keys)
        if (root.startsWith('$dir/')) root.substring(dir.length + 1).split('/').first,
      for (final made in _madeFolders)
        if (made.startsWith('$dir/')) made.substring(dir.length + 1).split('/').first,
    };
    return names.toList();
  }

  FileKind _kindOf(String path) {
    if (_fileAt(path) != null) return FileKind.file;
    if (path == '~' || path == '/tmp' || _madeFolders.contains(path) || _childrenOf(path).isNotEmpty) {
      return FileKind.dir;
    }
    throw FakeBoxRefusal('not_found', 'no $path');
  }

  DateTime _mtimeOf(String path) {
    final key = _contentOf(path);
    final ages = [
      for (final e in _demoTree.entries)
        if (e.key == key || e.key.startsWith('$key/')) e.value.age,
    ];
    final age = ages.isEmpty ? const Duration(days: 1) : ages.reduce((a, b) => a < b ? a : b);
    return _clock().subtract(age);
  }

  static (FileCategory, String) _typeOf(String path, FileKind kind) {
    if (kind == FileKind.dir) return (FileCategory.dir, 'inode/directory');
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    return _types[ext] ?? (FileCategory.binary, 'application/octet-stream');
  }

  /// Every worktree the box knows: the snapshot's, and those its tabs work in, less the removed.
  List<_DemoWorktree> _worktrees() {
    Folder? folderOf(String id) => _snapshot.folders.where((f) => f.folderId == id).firstOrNull;
    final out = <String, _DemoWorktree>{};
    for (final w in _snapshot.worktrees) {
      final f = folderOf(w.folderId);
      if (f != null) out[w.worktreeId] = _DemoWorktree(this, w.worktreeId, f, w.branch, w.base, live: w);
    }
    for (final a in _snapshot.agents) {
      final t = a.worktree;
      final f = folderOf(a.folderId);
      if (t == null || f == null) continue;
      final id = 'wt_${t.branch}';
      if (!out.containsKey(id) && !_removedWorktrees.contains(id)) {
        out[id] = _DemoWorktree(this, id, f, t.branch, t.base);
      }
    }
    return out.values.toList();
  }

  _DemoWorktree _worktree(String worktreeId) => _worktrees().firstWhere(
    (w) => w.id == worktreeId,
    orElse: () => throw FakeBoxRefusal('no_such_worktree', 'no worktree $worktreeId'),
  );

  /// The push of [folderId]'s main checkout as it is now, by the clock: the hook, the send, then pushed.
  PushJob? _pushJob(String folderId) {
    final p = _pushes[folderId];
    if (p == null) return null;
    final elapsed = _clock().difference(p.at);
    final done = elapsed >= _pushTime;
    final hookOutput = 'pre-push: pytest -q\n142 passed in 4.1s\n';
    final sendOutput = 'To github.com:example/shop-api.git\n   1a2b3c4..9f2c4e1  ${p.branch} -> ${p.branch}\n';
    return PushJob(
      jobId: p.jobId,
      state: done ? PushState.pushed : PushState.pushing,
      phase: elapsed < _hookTime ? PushPhase.hook : PushPhase.send,
      hook: 'pre-push',
      branch: p.branch,
      upstream: p.upstream,
      startedAt: p.at,
      finishedAt: done ? p.at.add(_pushTime) : null,
      elapsedMs: (done ? _pushTime : elapsed).inMilliseconds,
      output: elapsed < _hookTime ? 'pre-push: pytest -q\n' : hookOutput + (done ? sendOutput : ''),
      commits: done ? p.commits : null,
    );
  }

  /// A push that finished leaves its repository with nothing ahead: the folder's update, once.
  void _settlePush(String folderId) {
    final p = _pushes[folderId];
    if (p == null || p.settled || _clock().difference(p.at) < _pushTime) return;
    p.settled = true;
    final folder = _snapshot.folders.firstWhere((f) => f.folderId == folderId);
    emit(EventData.folderUpdated(folder.copyWith(ahead: 0)), origin: const EventOrigin(source: OriginSource.box));
  }

  /// Ends the live events: each listener gets its done event. It does not wait for them, so a listener that is
  /// never cancelled (a provider still alive) cannot hold it.
  void close() {
    _closed = true;
    for (final t in _queuedMerges.values) {
      t.cancel();
    }
    _queuedMerges.clear();
    unawaited(_live.close());
    unawaited(_pulses.close());
  }

  Approval _pendingApproval(String approvalId) => _snapshot.pending.approvals.firstWhere(
    (a) => a.approvalId == approvalId,
    orElse: () => throw FakeBoxRefusal('no_such_approval', 'no pending approval $approvalId'),
  );

  // ---- 1.14 (04 §4.11): the sysop's settings and activity, the repositories' context, uploads ----

  /// Changes the sysop's settings (`PATCH /sysop/config`, 1.14): any of the request's fields, checked as the box
  /// checks them; `meta.sysop` says them from now. A new autonomy is the sysop's state too.
  void updateSysopSettings(UpdateSysopConfigRequest r) {
    final s = _meta.sysop ?? (throw FakeBoxRefusal('sysop_down', 'this box has no sysop', retryable: true));
    if (r == const UpdateSysopConfigRequest() ||
        r.autonomy == Autonomy.unknown ||
        r.summaries == SummariesMode.unknown ||
        (r.countdown != null && (r.countdown! < 0 || r.countdown! > 30)) ||
        (r.brain != null && (r.brain == 'custom' || !(s.brains ?? const []).contains(r.brain))) ||
        (r.model != null && !(s.models ?? const []).contains(r.model))) {
      throw FakeBoxRefusal('bad_body', 'the sysop takes the brains and models meta lists, a countdown of 0 to 30 s');
    }
    if (r.autonomy case final autonomy?) updateSysopConfig(autonomy);
    _meta = _meta.copyWith(
      sysop: s.copyWith(
        autonomy: r.autonomy ?? s.autonomy,
        brain: r.brain ?? s.brain,
        model: r.model ?? s.model,
        countdown: r.countdown ?? s.countdown,
        autoname: r.autoname ?? s.autoname,
        autocontext: r.autocontext ?? s.autocontext,
        summaries: r.summaries ?? s.summaries,
      ),
    );
  }

  /// The contract's example [path], its times moved so that its moment is now.
  Map<String, Object?> _nowExample(String path) {
    final json = example(path);
    final shift = _clock().difference(DateTime.parse(json['server_time']! as String));
    return _shifted(json, shift)! as Map<String, Object?>;
  }

  /// What the sysop did on its own (`GET /sysop/events`): the contract's three events, of [repo] and after [since].
  SysopEventList sysopEvents({String? repo, DateTime? since}) {
    final all = SysopEventList.fromJson(_nowExample('sysop-event-list/mixed-events.json'));
    return all.copyWith(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      events: [
        for (final e in all.events)
          if ((repo == null || e.repo == repo) && (since == null || e.ts.isAfter(since))) e,
      ],
    );
  }

  late final List<AutomationItem> _automations = AutomationList.fromJson(_nowExample('automation-list/named.json'))
      .automations
      .toList();

  /// The schedules and triggers (`GET /sysop/automations`): one active, one paused, and those just ended.
  AutomationList automations() =>
      AutomationList(serverTime: _clock(), seq: _snapshot.headSeq, automations: List.unmodifiable(_automations));

  /// What each cancel left, to restore it as it was (the box keeps it 10 minutes).
  final Map<String, AutomationItem> _cancelled = {};

  /// Pauses, resumes, cancels or restores an automation (`POST /sysop/automations/{id}`); cancel requires [confirm].
  void automationAction(String automationId, AutomationAction action, {bool confirm = false}) {
    final i = _automations.indexWhere((a) => a.id == automationId);
    if (i < 0) throw FakeBoxRefusal('no_such_automation', 'no automation $automationId');
    if (action == AutomationAction.unknown) throw FakeBoxRefusal('bad_body', 'pause, resume or cancel');
    if (action.destructive && !confirm) {
      throw FakeBoxRefusal('confirm_required', 'confirm: true is required to cancel an automation');
    }
    final a = _automations[i];
    if (action == AutomationAction.restore) {
      final was = _cancelled.remove(automationId) ?? (throw FakeBoxRefusal('automation_failed', 'not cancelled'));
      _automations[i] = was;
      return;
    }
    if (a.state == AutomationState.ended) throw FakeBoxRefusal('automation_failed', '$automationId has ended');
    if (action == AutomationAction.cancel) _cancelled[automationId] = a;
    _automations[i] = switch (action) {
      AutomationAction.pause => a.copyWith(
        state: AutomationState.paused,
        nextAt: null,
        pausedBy: AutomationPausedBy.phone,
      ),
      AutomationAction.resume => a.copyWith(
        state: AutomationState.active,
        pausedBy: null,
        nextAt: _clock().add(const Duration(hours: 2)),
      ),
      _ => a.copyWith(state: AutomationState.ended, nextAt: null, endedAt: _clock(), why: 'cancelled from the app'),
    };
  }

  late final List<SysopNoteItem> _notes = SysopNoteList.fromJson(_nowExample('sysop-note-list/three-notes.json')).notes
      .toList();

  /// The sysop's notes (`GET /sysop/notes`), by name.
  SysopNoteList sysopNotes() =>
      SysopNoteList(serverTime: _clock(), seq: _snapshot.headSeq, notes: List.unmodifiable(_notes));

  /// Deletes a note (`DELETE /sysop/notes/{name}`): requires [confirm].
  void deleteSysopNote(String name, {bool confirm = false}) {
    if (!confirm) throw FakeBoxRefusal('confirm_required', 'confirm: true is required to delete a note');
    if (!_notes.any((n) => n.name == name)) throw FakeBoxRefusal('no_such_note', 'no note $name');
    _notes.removeWhere((n) => n.name == name);
  }

  /// How long the sysop takes to write a repository's context.
  Duration contextWriteTime = const Duration(seconds: 4);

  /// When each repository's context began to be written, by folder id.
  final Map<String, DateTime> _contextWrites = {};

  /// A repository's orientation (`GET /repos/{repo}/context`): ready, or being written (it finishes after
  /// [contextWriteTime]; a folder whose context the box was writing when it started finishes as well).
  RepoContextDetail repoContext(String repoId) {
    final folder = _snapshot.folders.firstWhere(
      (f) => f.folderId == repoId,
      orElse: () => throw FakeBoxRefusal('no_such_repo', 'no repository $repoId'),
    );
    if (!folder.git) throw FakeBoxRefusal('no_context', '${folder.name} is not a repository');
    if (folder.context?.state == RepoContextState.writing) _contextWrites.putIfAbsent(repoId, _clock);
    _settleContext(repoId);
    final now = _folder(repoId);
    final state = now.context?.state ?? RepoContextState.writing;
    final written = now.context?.writtenAt;
    return RepoContextDetail(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      repo: repoId,
      name: now.name,
      state: state,
      text: written == null ? null : _contextText(now),
      truncated: false,
      writtenAt: written,
      ageSec: written == null ? null : _clock().difference(written).inSeconds,
      baseCommit: written == null ? null : '02c1c5ce9ffb',
    );
  }

  static String _contextText(Folder f) =>
      '# ${f.name}\n\n'
      'Where things are in `${f.path}`, for the agents that work here.\n\n'
      '## Layout\n- `cmd/`: the entry points\n- `internal/`: the service, by feature\n- `docs/`: design notes\n\n'
      '## Build and test\n- `make test`: the fast suite (about 4 s)\n- `make check`: lint and the suite\n\n'
      '## Conventions\n- One commit per change, no trailers\n- Tests beside the code they cover\n';

  /// Writes a repository's context again (`POST /repos/{repo}/context/rewrite`): it is `writing` until
  /// [contextWriteTime] has passed, then `ready`, written now.
  void rewriteRepoContext(String repoId) {
    final folder = _folder(repoId);
    if (_contextWrites.containsKey(repoId)) return;
    _contextWrites[repoId] = _clock();
    emit(
      EventData.folderUpdated(
        folder.copyWith(
          context: RepoContext(state: RepoContextState.writing, writtenAt: folder.context?.writtenAt),
        ),
      ),
      origin: const EventOrigin(source: OriginSource.app, deviceId: 'd_demo'),
    );
    Timer(contextWriteTime, () {
      if (!_closed) _settleContext(repoId);
    });
  }

  /// A context written long enough ago becomes ready: the folder's update, once.
  void _settleContext(String repoId) {
    final at = _contextWrites[repoId];
    if (at == null || _clock().difference(at) < contextWriteTime) return;
    _contextWrites.remove(repoId);
    final folder = _folder(repoId);
    emit(
      EventData.folderUpdated(
        folder.copyWith(
          context: RepoContext(state: RepoContextState.ready, writtenAt: at.add(contextWriteTime)),
        ),
      ),
      origin: const EventOrigin(source: OriginSource.box),
    );
  }

  /// The box paths of the uploads, for `send`'s `attachments`.
  final Set<String> uploads = {};

  /// An image or a file from the phone (`POST /uploads`): kept as the box keeps a pasted image (under
  /// `~/.local/run/swarmbox/paste/`) or a file (under `/tmp/swarmbox-uploads/`), at most 10 MiB.
  UploadResult upload(Uint8List bytes, {required String mime, String? filename}) {
    if (bytes.isEmpty) throw FakeBoxRefusal('empty_upload', 'nothing to upload');
    if (bytes.length > 10 * 1024 * 1024) throw FakeBoxRefusal('too_large', 'an upload is 10 MiB at most');
    if (!RegExp(r'^[a-z]+/[a-z0-9.+-]+$').hasMatch(mime)) {
      throw FakeBoxRefusal('unsupported_media_type', 'an image or a file with its type');
    }
    if (filename != null &&
        (filename.isEmpty || filename.length > 255 || filename.contains('/') || filename.startsWith('.'))) {
      throw FakeBoxRefusal('bad_filename', 'a file name, without a folder');
    }
    final image = mime.startsWith('image/');
    final n = (uploads.length + 1).toString().padLeft(2, '0');
    final ext = mime.split('/').last.replaceAll('jpeg', 'jpg');
    final name = filename ?? (image ? 'img-$n.$ext' : 'upload-$n.bin');
    final path = image ? '~/.local/run/swarmbox/paste/$name' : '/tmp/swarmbox-uploads/$name';
    uploads.add(path);
    return UploadResult(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      ok: true,
      path: path,
      name: name,
      bytes: bytes.length,
      mime: mime,
    );
  }

  // ---- 1.14 (04 §4.11): box administration (`box.admin`) ----

  /// How long each phase of an administration job takes, by the box's clock.
  Duration adminStep = const Duration(seconds: 2);

  /// How long after its answer a restart takes the box down ([restarting]), and for how long.
  Duration restartDelay = const Duration(milliseconds: 300);
  Duration restartDowntime = const Duration(seconds: 3);

  DateTime? _restartAt;

  /// The box is restarting now: nothing answers until [restartDowntime] has passed.
  bool get restarting {
    final at = _restartAt;
    if (at == null) return false;
    final now = _clock();
    return !now.isBefore(at) && now.isBefore(at.add(restartDowntime));
  }

  final List<_FakeJob> _jobs = [];
  var _nextJob = 1;

  final List<StackProject> _stackProjects = [
    const StackProject(
      path: '~/swarmbox/mobile',
      repo: 'swarmbox',
      part: 'mobile',
      recipe: 'Flutter',
      trusted: false,
      built: false,
      agentActive: false,
      orphan: false,
    ),
    const StackProject(
      path: '~/shop-api',
      repo: 'shop-api',
      recipe: 'Go',
      trusted: true,
      built: true,
      agentActive: true,
      orphan: false,
    ),
    const StackProject(
      path: '~/swarmbox/site',
      repo: 'swarmbox',
      part: 'site',
      recipe: 'Node.js',
      trusted: true,
      built: false,
      agentActive: false,
      orphan: false,
    ),
  ];
  var _reclaimable = 1073741824;

  final List<BoxPackage> _packages = [
    const BoxPackage(name: 'gh', version: '2.83.1', description: 'GitHub CLI tool'),
    const BoxPackage(name: 'jq', version: '1.8.2', description: 'Lightweight command-line JSON processor'),
    const BoxPackage(name: 'ripgrep', version: '14.1.1', description: 'Fast line-oriented search program'),
  ];

  static const _packageIndex = <BoxPackage>[
    BoxPackage(name: 'awscli2', version: '2.31.4', description: 'Unified tool to manage your AWS services'),
    BoxPackage(name: 'bat', version: '0.26.0', description: 'A cat clone with syntax highlighting and Git integration'),
    BoxPackage(name: 'fd', version: '10.3.0', description: 'A simple, fast alternative to find'),
    BoxPackage(name: 'ffmpeg', version: '8.0', description: 'A complete solution to record, convert and stream media'),
    BoxPackage(name: 'gh', version: '2.83.1', description: 'GitHub CLI tool'),
    BoxPackage(name: 'google-cloud-sdk', version: '512.0.0', description: 'CLI for the Google Cloud Platform'),
    BoxPackage(name: 'htop', version: '3.4.1', description: 'An interactive process viewer'),
    BoxPackage(name: 'jq', version: '1.8.2', description: 'Lightweight command-line JSON processor'),
    BoxPackage(name: 'kubectl', version: '1.34.2', description: 'Kubernetes CLI'),
    BoxPackage(name: 'postgresql_17', version: '17.6', description: 'A powerful, open source relational database'),
    BoxPackage(name: 'redis', version: '8.2.1', description: 'An open source, advanced key-value store'),
    BoxPackage(name: 'ripgrep', version: '14.1.1', description: 'Fast line-oriented search program'),
    BoxPackage(name: 'sqlite', version: '3.50.4', description: 'A self-contained, serverless SQL database engine'),
    BoxPackage(name: 'terraform', version: '1.14.0', description: 'Infrastructure as code tool'),
    BoxPackage(name: 'yq-go', version: '4.48.1', description: 'Portable command-line YAML processor'),
  ];

  final List<BoxAddon> _addons = [
    for (final (name, description, installed, version, agent, restarts) in const [
      ('claude', 'Claude Code', true, '2.1.332', true, false),
      ('codex', 'Codex CLI', true, '0.71.0', true, false),
      ('opencode', 'OpenCode', false, null, true, false),
      ('antigravity', 'Antigravity', false, null, true, false),
      ('voice', 'Speech to text on the box', true, '0.4.0', false, true),
      ('local-models', 'Local GGUF models', true, '0.3.2', false, true),
    ])
      BoxAddon(
        name: name,
        description: description,
        installed: installed,
        version: version,
        isAgent: agent,
        canRemove: name != 'claude',
        canUpdate: installed,
        updateAvailable: name == 'codex',
        restartsService: restarts,
      ),
  ];

  final List<LocalModel> _models = [
    const LocalModel(
      id: 'qwen3-4b',
      sizeBytes: 2684354560,
      context: 32768,
      needMb: 7689,
      downloaded: true,
      loaded: false,
      isDefault: false,
    ),
    const LocalModel(
      id: 'qwen3-8b',
      sizeBytes: 5368709120,
      context: 32768,
      needMb: 10102,
      downloaded: true,
      loaded: true,
      isDefault: true,
    ),
  ];
  static const _gpuTotalMb = 16303;

  static const _modelIndex = <ModelSearchHit>[
    ModelSearchHit(
      repo: 'Qwen/Qwen3-8B-GGUF',
      ref: 'https://huggingface.co/Qwen/Qwen3-8B-GGUF/blob/main/Qwen3-8B-Q4_K_M.gguf',
      sizeBytes: 5368709120,
      needMb: 10102,
      score: 98,
    ),
    ModelSearchHit(
      repo: 'Qwen/Qwen3-14B-GGUF',
      ref: 'https://huggingface.co/Qwen/Qwen3-14B-GGUF/blob/main/Qwen3-14B-Q4_K_M.gguf',
      sizeBytes: 9663676416,
      needMb: 13900,
      score: 91,
    ),
    ModelSearchHit(
      repo: 'Qwen/Qwen3-32B-GGUF',
      ref: 'https://huggingface.co/Qwen/Qwen3-32B-GGUF/blob/main/Qwen3-32B-Q4_K_M.gguf',
      sizeBytes: 21474836480,
      needMb: 24500,
      score: 84,
    ),
    ModelSearchHit(
      repo: 'google/gemma-3-12b-it-GGUF',
      ref: 'https://huggingface.co/google/gemma-3-12b-it-GGUF/blob/main/gemma-3-12b-it-Q4_K_M.gguf',
      sizeBytes: 7730941132,
      needMb: 12100,
      score: 77,
    ),
  ];

  int get _gpuFreeMb =>
      _gpuTotalMb - _models.where((m) => m.loaded).fold<int>(0, (sum, m) => sum + (m.needMb ?? 0)) + 2800;

  /// Every job's state now, by the clock; a job that just ended has its effect, once.
  List<AdminJob> _settleJobs() => [for (final j in _jobs) j.settle(_clock(), adminStep)];

  AdminJob? _runningOf(String key) =>
      _settleJobs().where((j) => j.key == key && j.state == JobState.running).firstOrNull;

  /// The administration's jobs (`GET /jobs`): running first, then the newest ended, 50 at most.
  JobList jobs() {
    final all = _settleJobs();
    return JobList(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      jobs: [
        ...all.where((j) => j.state == JobState.running),
        ...all.reversed.where((j) => j.state != JobState.running),
      ].take(50).toList(),
    );
  }

  /// One job (`GET /jobs/{id}`), as it is now.
  JobResponse job(String jobId) {
    _settleJobs();
    final j = _jobs.where((j) => j.id == jobId).firstOrNull ?? (throw FakeBoxRefusal('job_lost', 'no job $jobId'));
    return _jobAnswer(j.settle(_clock(), adminStep));
  }

  JobResponse _jobAnswer(AdminJob job) => JobResponse(serverTime: _clock(), seq: _snapshot.headSeq, ok: true, job: job);

  /// Cancels a running job (`POST /jobs/{id}/cancel`): requires [confirm]; one that cannot be cancelled is refused.
  JobResponse cancelJob(String jobId, {bool confirm = false}) {
    if (!confirm) throw FakeBoxRefusal('confirm_required', 'confirm: true is required to cancel a job');
    final now = job(jobId).job;
    if (now.state != JobState.running || !now.cancellable) {
      throw FakeBoxRefusal('job_not_cancellable', '$jobId cannot be cancelled');
    }
    _jobs.firstWhere((j) => j.id == jobId).cancelledAt = _clock();
    return job(jobId);
  }

  /// Starts a job of [key] (one at a time per key, as `jobs.mjs` runs them: `job_busy` with the running one).
  JobResponse _startJob(
    String key,
    String action,
    String? target,
    List<(String, String)> phases, {
    required String done,
    void Function()? effect,
    bool cancellable = false,
  }) {
    final running = _runningOf(key);
    if (running != null) {
      throw FakeBoxRefusal('job_busy', 'a ${running.key} job runs already', details: {'job': running.toJson()});
    }
    final j = _FakeJob(
      id: 'job-${_nextJob++}',
      key: key,
      action: action,
      target: target,
      phases: phases,
      startedAt: _clock(),
      done: done,
      effect: effect,
      cancellable: cancellable,
    );
    _jobs.add(j);
    return _jobAnswer(j.settle(_clock(), adminStep));
  }

  /// Restarts the box (`POST /box/restart`): requires [confirm]. It answers first; after [restartDelay] it is
  /// [restarting] for [restartDowntime], then back.
  JobResponse restartBox({bool confirm = false}) {
    if (!confirm) throw FakeBoxRefusal('confirm_required', 'confirm: true is required to restart the box');
    final answer = _startJob('box', 'restart', null, [
      ('restart', 'asking the host warden to restart the box'),
    ], done: 'the box restarted');
    _restartAt = _clock().add(restartDelay);
    return answer;
  }

  /// The store and the projects with a devenv (`GET /stacks`): one waits for trust.
  StackList stacks() {
    _settleJobs();
    return StackList(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      available: true,
      state: StackState.ready,
      nixVersion: '2.35.6',
      storeUsedBytes: 4294967296,
      storeFreeBytes: 18253611008,
      reclaimableBytes: _reclaimable,
      projects: List.unmodifiable(_stackProjects),
      runningJob: _runningOf('stacks'),
    );
  }

  /// Trusts or builds a project (`POST /stacks/project`): the stacks' job, through its phases.
  JobResponse stackProject(String path, StackProjectAction action) {
    _settleJobs();
    final i = _stackProjects.indexWhere((p) => p.path == path);
    if (i < 0) throw FakeBoxRefusal('unknown_project', 'no project with a devenv at $path');
    if (_stackProjects[i].orphan) throw FakeBoxRefusal('orphan_project', '$path is gone');
    if (action == StackProjectAction.unknown) throw FakeBoxRefusal('bad_body', 'trust or build');
    final trust = action == StackProjectAction.trust;
    return _startJob(
      'stacks',
      trust ? 'trust' : 'build',
      path,
      [
        if (trust) ('trust', 'direnv: allowing $path/.envrc'),
        ('evaluate', 'evaluating devenv.nix…'),
        ('building', "copying path '/nix/store/…-${_stackProjects[i].recipe?.toLowerCase()}' from cache.nixos.org"),
        ('ready', 'devenv: environment ready'),
      ],
      done: '$path is ready',
      effect: () => _stackProjects[i] = _stackProjects[i].copyWith(trusted: true, built: true),
      cancellable: true,
    );
  }

  /// Frees the store's unused space (`POST /stacks/gc`): requires [confirm].
  JobResponse stackGc({bool confirm = false}) {
    if (!confirm) throw FakeBoxRefusal('confirm_required', 'confirm: true is required to free the store');
    return _startJob(
      'stacks',
      'gc',
      null,
      [('collect', 'finding store paths no stack uses…'), ('delete', 'deleting 1,284 store paths')],
      done: 'freed 1.0 GiB',
      effect: () => _reclaimable = 0,
    );
  }

  /// The box-wide packages (`GET /packages`).
  PackageList packages() {
    _settleJobs();
    return PackageList(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      available: true,
      setUp: true,
      packages: List.unmodifiable(_packages),
      runningJob: _runningOf('stacks'),
    );
  }

  /// nixpkgs' packages that match [query] (`GET /packages/search?q=`), by name or description.
  PackageSearchResult searchPackages(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty || q.length > 200) throw FakeBoxRefusal('bad_search', 'a query of 1 to 200 characters');
    _settleJobs();
    final installed = {for (final p in _packages) p.name};
    final hits = [
      for (final p in _packageIndex)
        if (p.name.contains(q) || (p.description ?? '').toLowerCase().contains(q))
          PackageSearchHit(
            name: p.name,
            version: p.version,
            description: p.description,
            installed: installed.contains(p.name),
          ),
    ];
    return PackageSearchResult(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      query: query.trim(),
      total: hits.length,
      results: hits,
    );
  }

  /// Adds or removes a package (`POST /packages/{name}`): the stacks' job (they share the store); remove requires
  /// [confirm].
  JobResponse packageAction(String name, PackageAction action, {bool confirm = false}) {
    _settleJobs();
    if (action == PackageAction.unknown) throw FakeBoxRefusal('bad_body', 'add or remove');
    if (action.destructive && !confirm) {
      throw FakeBoxRefusal('confirm_required', 'confirm: true is required to remove a package');
    }
    final known =
        _packageIndex.where((p) => p.name == name).firstOrNull ?? _packages.where((p) => p.name == name).firstOrNull;
    final add = action == PackageAction.add;
    if (known == null || (!add && !_packages.any((p) => p.name == name))) {
      throw FakeBoxRefusal('bad_packages', 'no package $name to ${action.name}');
    }
    return _startJob(
      'stacks',
      add ? 'add' : 'remove',
      name,
      add
          ? [
              ('resolve', 'resolving nixpkgs#$name…'),
              ('download', "copying path '/nix/store/…-$name-${known.version}' from cache.nixos.org"),
              ('link', 'linking $name into the box profile'),
            ]
          : [('unlink', 'removing $name from the box profile')],
      done: add ? '$name is installed' : '$name is removed',
      effect: () {
        _packages.removeWhere((p) => p.name == name);
        if (add) {
          _packages
            ..add(known)
            ..sort((a, b) => a.name.compareTo(b.name));
        }
      },
      cancellable: add,
    );
  }

  /// The addons (`GET /addons`).
  AddonList addons() {
    _settleJobs();
    return AddonList(serverTime: _clock(), seq: _snapshot.headSeq, addons: List.unmodifiable(_addons));
  }

  /// Turns an addon on or off (`POST /addons/{name}`): its own job; one that restarts the web service says so in a
  /// phase.
  JobResponse addonAction(String name, AddonAction action) {
    _settleJobs();
    final i = _addons.indexWhere((a) => a.name == name);
    if (i < 0) throw FakeBoxRefusal('unknown_addon', 'no addon $name');
    if (action == AddonAction.unknown) throw FakeBoxRefusal('bad_body', 'enable or disable');
    final enable = action == AddonAction.enable;
    if (!enable && !_addons[i].canRemove) throw FakeBoxRefusal('addon_remove_refused', '$name cannot be removed');
    return _startJob(
      'addon:$name',
      enable ? 'enable' : 'disable',
      name,
      [
        (enable ? 'install' : 'remove', enable ? 'installing the $name addon…' : 'removing the $name addon…'),
        if (_addons[i].restartsService) ('restart', 'restarting the box service'),
      ],
      done: enable ? '$name is on' : '$name is off',
      effect: () => _addons[i] = _addons[i].copyWith(
        installed: enable,
        version: enable ? (_addons[i].version ?? '1.0.0') : null,
        canUpdate: enable,
      ),
    );
  }

  /// The local models (`GET /models`): two, one loaded on the GPU.
  ModelList models() {
    _settleJobs();
    final loaded = _models.where((m) => m.loaded).firstOrNull;
    return ModelList(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      available: true,
      activeModel: _models.where((m) => m.isDefault).firstOrNull?.id,
      loadedModel: loaded?.id,
      device: 'gpu',
      gpuFreeMb: _gpuFreeMb,
      gpuTotalMb: _gpuTotalMb,
      models: List.unmodifiable(_models),
      runningJob: _runningOf('models'),
    );
  }

  /// Acts on a local model (`POST /models/{id}`): load and remove are jobs; unload and default are done at once (null:
  /// the box's ack). Remove requires [confirm], and the default model is in use.
  JobResponse? modelAction(String modelId, ModelAction action, {bool confirm = false}) {
    _settleJobs();
    final i = _models.indexWhere((m) => m.id == modelId);
    if (i < 0) throw FakeBoxRefusal('unknown_model', 'no model $modelId');
    switch (action) {
      case ModelAction.load:
        return _startJob(
          'models',
          'load',
          modelId,
          [('unload', 'stopping the model server'), ('load', 'loading $modelId into the GPU…')],
          done: '$modelId is loaded',
          effect: () {
            for (final (j, m) in _models.indexed) {
              _models[j] = m.copyWith(loaded: m.id == modelId);
            }
          },
        );
      case ModelAction.unload:
        _models[i] = _models[i].copyWith(loaded: false);
        return null;
      case ModelAction.makeDefault:
        for (final (j, m) in _models.indexed) {
          _models[j] = m.copyWith(isDefault: j == i);
        }
        return null;
      case ModelAction.remove:
        if (!confirm) throw FakeBoxRefusal('confirm_required', 'confirm: true is required to remove a model');
        if (_models[i].isDefault) throw FakeBoxRefusal('model_in_use', '$modelId is the model of the settings');
        return _startJob(
          'models',
          'remove',
          modelId,
          [('remove', 'deleting $modelId.gguf')],
          done: '$modelId is removed',
          effect: () => _models.removeWhere((m) => m.id == modelId),
        );
      case ModelAction.unknown:
        throw FakeBoxRefusal('bad_body', 'load, unload, default or remove');
    }
  }

  /// Hugging Face's GGUF files that match [query] (`GET /models/search?q=`), each with whether it fits the GPU in place
  /// of the model loaded now.
  ModelSearchResult searchModels(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty || q.length > 200) throw FakeBoxRefusal('bad_model_search', 'a query of 1 to 200 characters');
    const room = _gpuTotalMb - 1500;
    return ModelSearchResult(
      serverTime: _clock(),
      seq: _snapshot.headSeq,
      query: query.trim(),
      results: [
        for (final h in _modelIndex)
          if (h.repo.toLowerCase().contains(q)) h.copyWith(fits: (h.needMb ?? 0) <= room),
      ],
    );
  }

  /// Downloads a `.gguf` into the catalogue (`POST /models/add`), as [name] or the file's own name.
  JobResponse addModel(String ref, {String? name}) {
    final hit = _modelIndex.where((h) => h.ref == ref).firstOrNull;
    if (hit == null || !ref.endsWith('.gguf')) throw FakeBoxRefusal('bad_model_ref', 'a .gguf file of Hugging Face');
    final file = ref.split('/').last;
    final id = name ?? file.replaceAll(RegExp(r'\.gguf$'), '').toLowerCase();
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{0,40}$').hasMatch(id)) {
      throw FakeBoxRefusal('bad_model_name', 'a model name of lower-case letters, digits, dots and dashes');
    }
    return _startJob(
      'models',
      'add',
      id,
      [('verify', 'checking $file on Hugging Face'), ('download', 'downloading $file…'), ('catalogue', 'adding $id')],
      done: '$id is downloaded',
      effect: () => _models.add(
        LocalModel(
          id: id,
          sizeBytes: hit.sizeBytes,
          needMb: hit.needMb,
          downloaded: true,
          loaded: false,
          isDefault: false,
        ),
      ),
      cancellable: true,
    );
  }

  /// Updates an inference engine (a job), or resets it (requires [confirm]; null, the box's ack)
  /// (`POST /models/engine`).
  JobResponse? modelEngine(ModelEngineAction action, {ModelEngineBackend? backend, bool confirm = false}) {
    if (backend == ModelEngineBackend.unknown) throw FakeBoxRefusal('bad_engine_backend', 'llamacpp or basalt');
    switch (action) {
      case ModelEngineAction.update:
        final engine = backend?.name ?? 'llamacpp';
        return _startJob('models', 'engine_update', engine, [
          ('download', 'downloading the latest $engine'),
          ('install', 'installing $engine'),
        ], done: '$engine is up to date');
      case ModelEngineAction.reset:
        if (!confirm) throw FakeBoxRefusal('confirm_required', 'confirm: true is required to reset an engine');
        return null;
      case ModelEngineAction.unknown:
        throw FakeBoxRefusal('bad_body', 'update or reset');
    }
  }
}

/// A job of the fake box's administration: its phases, one [FakeBox.adminStep] each by the clock, then its effect,
/// once.
final class _FakeJob {
  _FakeJob({
    required this.id,
    required this.key,
    required this.action,
    required this.target,
    required this.phases,
    required this.startedAt,
    required this.done,
    required this.cancellable,
    this.effect,
  });

  final String id;
  final String key;
  final String action;
  final String? target;
  final List<(String, String)> phases;
  final DateTime startedAt;
  final String done;
  final bool cancellable;
  final void Function()? effect;
  DateTime? cancelledAt;
  var _settled = false;

  AdminJob settle(DateTime now, Duration step) {
    final cancelled = cancelledAt;
    final at = (cancelled ?? now).difference(startedAt);
    final reached = step.inMicroseconds == 0 ? phases.length : at.inMicroseconds ~/ step.inMicroseconds;
    final ended = cancelled == null && reached >= phases.length;
    if (ended && !_settled) {
      _settled = true;
      effect?.call();
    }
    final current = reached.clamp(0, phases.length - 1);
    final lines = [
      for (final (i, p) in phases.indexed)
        if (i <= current) p.$2,
    ];
    final state = cancelled != null
        ? JobState.cancelled
        : ended
        ? JobState.ok
        : JobState.running;
    return AdminJob(
      id: id,
      key: key,
      action: action,
      target: target,
      state: state,
      cancellable: cancellable && state == JobState.running,
      phase: state == JobState.running ? phases[current].$1 : null,
      phases: [
        for (final (i, p) in phases.indexed)
          JobPhase(
            name: p.$1,
            state: switch (state) {
              JobState.ok => JobPhaseState.ok,
              _ when i < current => JobPhaseState.ok,
              JobState.cancelled when i == current => JobPhaseState.failed,
              JobState.cancelled => JobPhaseState.skipped,
              _ when i == current => JobPhaseState.running,
              _ => JobPhaseState.pending,
            },
          ),
      ],
      progress: switch (state) {
        JobState.ok => done,
        JobState.cancelled => 'cancelled',
        _ => phases[current].$2,
      },
      logTail: [...lines, if (state == JobState.ok) done, if (state == JobState.cancelled) 'cancelled', ''].join('\n'),
      message: switch (state) {
        JobState.ok => done,
        JobState.cancelled => 'cancelled: nothing was changed',
        _ => null,
      },
      error: state == JobState.cancelled ? 'job_cancelled' : null,
      startedAt: startedAt,
      endedAt: switch (state) {
        JobState.ok => startedAt.add(step * phases.length),
        JobState.cancelled => cancelled,
        _ => null,
      },
    );
  }
}
