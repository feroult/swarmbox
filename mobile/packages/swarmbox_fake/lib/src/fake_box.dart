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
    return FakeBox(
      snapshot: Snapshot.fromJson(_shifted(json, shift)! as Map<String, Object?>),
      meta: BoxMeta.fromJson(_shifted(example('meta/box-with-sysop.json'), shift)! as Map<String, Object?>),
      clock: now,
    );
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

  /// The state now (`GET /snapshot`).
  Snapshot get snapshot => _snapshot.copyWith(serverTime: _clock(), seq: _snapshot.headSeq);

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
  BoxEvent setStatus(String agentId, AgentState state, {int? progress, String? message, String? blockedKind}) {
    agent(agentId);
    return emit(
      EventData.agentStatus(
        AgentStatus(
          agentId: agentId,
          state: state,
          progress: progress,
          message: message,
          blockedKind: blockedKind,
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

  /// Ends the live events: each listener gets its done event. It does not wait for them, so a listener that is
  /// never cancelled (a provider still alive) cannot hold it.
  void close() => unawaited(_live.close());

  Approval _pendingApproval(String approvalId) => _snapshot.pending.approvals.firstWhere(
    (a) => a.approvalId == approvalId,
    orElse: () => throw FakeBoxRefusal('no_such_approval', 'no pending approval $approvalId'),
  );
}
