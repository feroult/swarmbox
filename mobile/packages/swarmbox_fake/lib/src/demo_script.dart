import 'dart:async';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'fake_box.dart';

/// Keeps the design's box alive for the demo mode: on each [beat], Auth Retry Fix runs its tests a little further, and
/// when they pass it starts again, so the screens show live work; and the sysop answers what was asked of it with a
/// look at the box (its tabs, what they say, a file and a web page), so its words can be seen. The caller owns the clock (a timer in the app, a
/// plain loop in tests).
class DemoScript {
  DemoScript(this.box);

  final FakeBox box;

  /// How far each beat moves the tests.
  static const step = 4;

  static const _agentId = 't1';
  static const _tests = 142;

  int _beats = 0;

  /// One beat of the demo; returns the events it caused.
  List<BoxEvent> beat() {
    _beats++;
    return [..._answer(), ..._work()];
  }

  /// The goals the app sent and the sysop has not taken yet, answered.
  List<BoxEvent> _answer() => [
    for (final g in box.snapshot.sysop?.goals ?? const <Goal>[])
      if (g.state == GoalState.queued) box.endGoal(g.goalId, GoalState.done, reply: _look()),
  ];

  /// The sysop's look at the box: each tab by name and id, with its summary or what it is doing.
  String _look() {
    final lines = [
      for (final a in box.snapshot.agents) '- **${a.title}** (${a.agentId}): ${a.summary?.text ?? a.state.name}',
    ];
    return 'Here is the box now:\n${lines.join('\n')}\n\n'
        'The service is described in ~/shop-api/README.md, and the guide is at https://swarmbox.dev/docs.';
  }

  List<BoxEvent> _work() {
    final agent = box.snapshot.agents.where((a) => a.agentId == _agentId).firstOrNull;
    if (agent == null) return const [];
    final progress = agent.progress ?? 0;
    if (agent.state == AgentState.done) {
      return [box.setStatus(_agentId, AgentState.working, progress: 0, message: _running(0))];
    }
    if (progress + step >= 100) {
      // The turn ended: the sysop sums it up (sysop-first-design §3.2).
      final done = box.setStatus(_agentId, AgentState.done, message: '$_tests of $_tests passed');
      final summary = box.setSummary(
        _agentId,
        AgentSummary(
          text: 'Ran the retry tests: all $_tests pass after the expiry fix. The diff is ready for review.',
          attention: SummaryAttention.review,
          at: done.ts,
          trigger: SummaryTrigger.turn,
          state: AgentState.done,
          prompt: 1,
        ),
      );
      return [done, summary];
    }
    final next = progress + step;
    final status = box.setStatus(_agentId, AgentState.working, progress: next, message: _running(next));
    // What it does this very second, live (`agent.pulse`): the card's line follows it.
    box.pulse(_agentId, PulseKind.test, 'pytest -q (${(_tests * next / 100).round()}/$_tests)', progress: next);
    return [status];
  }

  /// How many beats ran.
  int get beats => _beats;

  static String _running(int progress) => 'pytest -q · ${(_tests * progress / 100).round()} of $_tests';
}

/// Where the demo's story stands (mobile plan M80): a goal given, the agent at work, its question for you, its finish,
/// a worktree to merge, and the end.
enum DemoStoryStage {
  /// The goal is given and the sysop reads the repository.
  goal,

  /// The agent works on it.
  working,

  /// The agent waits for you to allow a risky command: the story pauses.
  approval,

  /// Allowed, the agent finishes.
  finishing,

  /// Its worktree is ready to merge: the story pauses until you merge it.
  merge,

  /// Merged: the story is over (the app offers to connect your own box).
  ended,
}

/// The demo box as a two-minute story a store reviewer can follow without a box (`?demo=story`, and Connect's "Try
/// the demo box"): a goal is given, an agent works on it and asks to run a risky command, and after the hold-to-allow
/// it finishes in a worktree, which is ready to merge; the merge succeeds and the story ends. It pauses whenever it
/// waits for you: on the approval (cancelled, the agent asks again) and on the merge. Goals you send meanwhile are
/// answered. The caller owns the clock, as with [DemoScript].
class DemoStory {
  DemoStory(this.box) {
    _sub = box.events.listen(_heard);
  }

  /// A box for the story: the design's repositories with nothing in them yet, the sysop idle.
  static FakeBox newBox({DateTime Function()? clock}) {
    final design = FakeBox.design(clock: clock);
    final s = design.snapshot;
    return FakeBox(
      snapshot: s.copyWith(
        agents: const [],
        worktrees: const [],
        parked: const [],
        pending: const Pending(),
        activeAgentId: null,
        sysop: s.sysop?.copyWith(state: SysopState.idle, sentence: 'ready', queueLen: 0, goals: const []),
      ),
      meta: design.meta,
      clock: clock,
    );
  }

  final FakeBox box;
  late final StreamSubscription<BoxEvent> _sub;
  final _stages = StreamController<DemoStoryStage>.broadcast();

  /// The story's goal, as if spoken to the app.
  static const goalText = 'Add jitter to the payment retries and get it ready to merge';

  static const agentId = 'ts1';
  static const branch = 'retry-jitter';
  static const worktreeId = 'wt_$branch';
  static const command = 'sudo apt-get install -y libpq-dev';
  static const _tests = 142;

  /// How far each working beat moves the agent: about 20 s to the approval, 15 s after it (a beat of 2 s).
  static const _before = 5;
  static const _after = 7;
  static const _askAt = 50;

  var _stage = DemoStoryStage.goal;
  var _beats = 0;
  var _asks = 0;
  String? _goalId;
  ApprovalState? _decided;
  final _answered = <String>{};

  /// Where the story stands now.
  DemoStoryStage get stage => _stage;

  /// Each new stage, as it comes.
  Stream<DemoStoryStage> get stages => _stages.stream;

  /// Whether the story waits for you now (it does nothing on a beat until you act).
  bool get waiting => _stage == DemoStoryStage.approval || _stage == DemoStoryStage.merge;

  String get _approvalId => 'ap_story$_asks';

  /// What the person decided on the held command, heard as it happens and acted on at the next beat.
  void _heard(BoxEvent e) {
    if (e.data case ApprovalResolvedEvent(:final resolved) when resolved.approvalId == _approvalId) {
      _decided = resolved.state;
    }
  }

  void _to(DemoStoryStage stage) {
    _stage = stage;
    if (!_stages.isClosed) _stages.add(stage);
  }

  /// One beat of the story; returns the events it caused.
  List<BoxEvent> beat() {
    _beats++;
    return [..._answer(), ..._advance()];
  }

  /// How many beats ran.
  int get beats => _beats;

  /// The goals the person sent meanwhile, answered with where the story stands.
  List<BoxEvent> _answer() => [
    for (final g in box.snapshot.sysop?.goals ?? const <Goal>[])
      if (g.state == GoalState.queued && g.goalId != _goalId && _answered.add(g.goalId))
        box.endGoal(g.goalId, GoalState.done, reply: _whereItStands()),
  ];

  String _whereItStands() => switch (_stage) {
    DemoStoryStage.goal || DemoStoryStage.working || DemoStoryStage.finishing =>
      'Retry Jitter is adding jitter to the payment retries in a worktree. I will tell you when it is ready to merge.',
    DemoStoryStage.approval => 'Retry Jitter waits for you: it asks to run `$command`. Hold Allow to let it.',
    DemoStoryStage.merge => 'The branch $branch is ready: 2 commits, all $_tests tests pass. Merge it from home.',
    DemoStoryStage.ended => 'Done: $branch is merged into main.',
  };

  List<BoxEvent> _advance() => switch (_stage) {
    DemoStoryStage.goal => _give(),
    DemoStoryStage.working => _work(_before, until: _askAt, then: _ask),
    DemoStoryStage.approval => _afterDecision(),
    DemoStoryStage.finishing => _work(_after, until: 100, then: _finish),
    DemoStoryStage.merge => _afterMerge(),
    DemoStoryStage.ended => const [],
  };

  Step _step(String n, String fn, String label, StepState state, {String? agent}) => Step(
    stepId: '$_goalId.$n',
    goalId: _goalId!,
    fn: fn,
    label: label,
    agentId: agent,
    state: state,
    at: box.snapshot.serverTime,
  );

  /// Beat 1: the goal is given; beat 2: the sysop opens an agent in a new worktree for it.
  List<BoxEvent> _give() {
    if (_goalId == null) {
      final goal = box.sendGoal(goalText, source: GoalSource.appVoice);
      _goalId = goal.goalId;
      return [
        box.emit(
          EventData.goalStarted(GoalRef(goalId: goal.goalId)),
          subject: EventSubject(goalId: goal.goalId),
        ),
        box.setSysop(state: SysopState.working, sentence: 'reading shop-api'),
        box.step(_step('1', 'read_tab', 'read shop-api · src/payments/retry.py', StepState.running)),
      ];
    }
    final folder = box.snapshot.folders.first;
    final opened = box.openTab(
      Agent(
        agentId: agentId,
        index: 1,
        title: 'Retry Jitter',
        kind: AgentKind.claude,
        state: AgentState.working,
        progress: 0,
        message: 'reading src/payments/retry.py',
        program: 'claude',
        cwd: '${folder.path}/.worktrees/$branch',
        folderId: folder.folderId,
        branch: branch,
        worktree: const AgentWorktree(branch: branch, base: 'main'),
        context: SessionContext.ready,
        isActive: true,
        stateSince: box.snapshot.serverTime,
      ),
    );
    _to(DemoStoryStage.working);
    return [
      box.step(_step('1', 'read_tab', 'read shop-api · src/payments/retry.py', StepState.ok)),
      opened,
      box.step(
        _step('2', 'run', 'run Retry Jitter · add full jitter to the retries', StepState.running, agent: agentId),
      ),
      box.setSysop(state: SysopState.working, sentence: 'Retry Jitter is on it'),
    ];
  }

  /// A working beat: the agent moves by [step], and at [until] does [then].
  List<BoxEvent> _work(int step, {required int until, required List<BoxEvent> Function() then}) {
    final progress = box.agent(agentId).progress ?? 0;
    if (progress + step >= until) return then();
    final next = progress + step;
    final testing = next > 70;
    final message = testing
        ? 'pytest -q · ${(_tests * (next - 70) / 30).round()} of $_tests'
        : 'editing src/payments/retry.py';
    final status = box.setStatus(agentId, AgentState.working, progress: next, message: message);
    box.pulse(agentId, testing ? PulseKind.test : PulseKind.edit, message, progress: next);
    return [status];
  }

  /// The agent needs the Postgres headers its tests use: the sysop holds the install for you (high risk: a
  /// hold-to-allow), and the agent waits.
  List<BoxEvent> _ask() {
    _asks++;
    _decided = null;
    final events = [
      // The agent stopped for the sysop, which holds the command for you (not a dialog of the agent's own).
      box.setStatus(agentId, AgentState.idle, message: 'needs libpq-dev to build the Postgres driver'),
      box.setSummary(
        agentId,
        AgentSummary(
          text: 'Needs $command to build the Postgres driver its tests use. The sysop holds it for you to allow.',
          attention: SummaryAttention.waiting,
          at: box.snapshot.serverTime,
          trigger: SummaryTrigger.turn,
          state: AgentState.idle,
          prompt: 1,
        ),
      ),
      box.step(_step('2', 'run', 'run Retry Jitter · add full jitter to the retries', StepState.ok, agent: agentId)),
      box.step(_step('3', 'run', 'run Retry Jitter · waiting for you', StepState.running, agent: agentId)),
      box.hold(
        Approval(
          approvalId: _approvalId,
          goalId: _goalId!,
          agentId: agentId,
          mode: ApprovalMode.approval,
          risk: Risk.high,
          reasons: const ['sudo', 'system package'],
          action: 'run',
          text: command,
          state: ApprovalState.pending,
        ),
      ),
      box.setSysop(state: SysopState.approval, sentence: 'waiting for you: allow in shop-api?'),
    ];
    _to(DemoStoryStage.approval);
    return events;
  }

  /// Paused on the approval until the person decides: allowed, the agent goes on; cancelled, it asks again.
  List<BoxEvent> _afterDecision() {
    final decided = _decided;
    if (decided == null) return const [];
    _decided = null;
    if (decided != ApprovalState.allowed) {
      // A beat to say so, then the same question once more: the story cannot go on without it.
      _to(DemoStoryStage.working);
      return [
        box.say(_goalId!, 'Cancelled. The tests need the Postgres headers, so Retry Jitter asks once more.'),
        box.setStatus(agentId, AgentState.working, progress: _askAt - _before, message: 'looking for another way'),
      ];
    }
    _to(DemoStoryStage.finishing);
    return [
      box.emit(
        EventData.goalStarted(GoalRef(goalId: _goalId!)),
        subject: EventSubject(goalId: _goalId),
      ),
      box.step(_step('3', 'run', 'run Retry Jitter · $command', StepState.ok, agent: agentId)),
      box.step(_step('4', 'run', 'run Retry Jitter · pytest -q', StepState.running, agent: agentId)),
      box.setSummary(agentId, null),
      box.setStatus(agentId, AgentState.working, progress: _askAt, message: 'installing libpq-dev'),
      box.setSysop(state: SysopState.working, sentence: 'Retry Jitter runs the tests'),
    ];
  }

  /// The tests pass: the agent is done, its worktree waits to be merged, and the sysop says so.
  List<BoxEvent> _finish() {
    final done = box.setStatus(agentId, AgentState.done, message: '$_tests of $_tests passed');
    final events = [
      done,
      box.setSummary(
        agentId,
        AgentSummary(
          text:
              'Added full jitter to the payment retries and capped the backoff at 30 s: all $_tests tests pass. '
              'The branch is ready to merge.',
          attention: SummaryAttention.review,
          at: done.ts,
          trigger: SummaryTrigger.done,
          state: AgentState.done,
          prompt: 1,
        ),
      ),
      box.step(_step('4', 'run', 'run Retry Jitter · $_tests passed', StepState.ok, agent: agentId)),
      box.emit(
        EventData.worktreeUpdated(
          Worktree(
            worktreeId: worktreeId,
            folderId: box.snapshot.folders.first.folderId,
            branch: branch,
            base: 'main',
            ahead: 2,
            uncommitted: 0,
            canMerge: true,
            conflicts: 0,
            createdAt: box.snapshot.serverTime,
          ),
        ),
      ),
      box.endGoal(
        _goalId!,
        GoalState.done,
        reply:
            'Done: the payment retries now use full jitter, capped at 30 s. All $_tests tests pass in `$branch`, '
            '2 commits ahead of main. Merge it when you are ready.',
      ),
      box.setSysop(state: SysopState.idle, sentence: '$branch is ready to merge'),
    ];
    _to(DemoStoryStage.merge);
    return events;
  }

  /// Paused until the worktree is merged; then the story ends.
  List<BoxEvent> _afterMerge() {
    if (box.snapshot.worktrees.any((w) => w.worktreeId == worktreeId)) return const [];
    _to(DemoStoryStage.ended);
    return [box.setSysop(state: SysopState.idle, sentence: 'merged $branch into main')];
  }

  void close() {
    unawaited(_sub.cancel());
    unawaited(_stages.close());
  }
}
