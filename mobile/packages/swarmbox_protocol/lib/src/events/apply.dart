import '../models/agent.dart';
import '../models/enums.dart';
import '../models/goal.dart';
import '../models/snapshot.dart';
import '../models/sysop.dart';
import 'box_event.dart';
import 'event_data.dart';
import 'payloads.dart';

/// An event of another epoch than the snapshot's: the journal was reset, so the snapshot must be reloaded (04 §4.3).
final class EpochMismatch implements Exception {
  const EpochMismatch(this.snapshotEpoch, this.eventEpoch);

  final String snapshotEpoch;
  final String eventEpoch;

  @override
  String toString() => 'EpochMismatch: the snapshot is of epoch $snapshotEpoch, the event of $eventEpoch';
}

/// What each event changes in the state: the meaning of event.schema.json's types, in one place, for the app and for
/// the fake box alike.
extension ApplyEvent on Snapshot {
  /// The sysop's conversation keeps its last goals only (sysop.schema.json).
  static const maxGoals = 15;

  /// This state after [event]. An event at or before [headSeq] changes nothing, so a replay is harmless; an event of
  /// another epoch throws [EpochMismatch]; an [UnknownEvent] only moves [headSeq].
  Snapshot apply(BoxEvent event) {
    if (event.seq.epoch != epoch) throw EpochMismatch(epoch, event.seq.epoch);
    if (event.seq.n <= headSeq.n) return this;
    final next = copyWith(headSeq: event.seq, seq: event.seq, serverTime: event.ts);
    return switch (event.data) {
      AgentAdded(:final agent) || AgentUpdated(:final agent) => next._putAgent(agent),
      AgentStatusChanged(:final status) => next._agentStatus(status),
      AgentRemoved(agent: AgentRef(:final agentId)) => next.copyWith(
        agents: [
          for (final a in agents)
            if (a.agentId != agentId) a,
        ],
        activeAgentId: activeAgentId == agentId ? null : activeAgentId,
      ),
      SysopStateChanged(:final status) => next._sysopState(status),
      GoalCreated(:final goal) => next._withSysop((s) => s.copyWith(goals: _putGoal(s.goals, goal))),
      GoalStarted(goal: GoalRef(:final goalId)) => next._goal(goalId, (g) => g.copyWith(state: GoalState.running)),
      GoalStepped(:final step) => next._goal(
        step.goalId,
        (g) => g.copyWith(steps: _put(g.steps, step, (s) => s.stepId)),
      ),
      GoalSay(said: GoalSaid(:final goalId, :final text)) => next._goal(goalId, (g) => g.copyWith(reply: text)),
      GoalEndedEvent(
        ended: GoalEnded(:final goalId, :final state, :final reply, :final quiet, :final errorCode, :final errorUntil),
      ) =>
        next._goal(
          goalId,
          (g) => g.copyWith(
            state: state,
            reply: reply ?? g.reply,
            endedAt: event.ts,
            quiet: quiet ?? g.quiet,
            errorCode: errorCode,
            errorUntil: errorUntil,
          ),
        ),
      ApprovalPending(:final approval) =>
        next
            .copyWith(pending: pending.copyWith(approvals: _put(pending.approvals, approval, (a) => a.approvalId)))
            ._goal(approval.goalId, (g) => g.isLive ? g.copyWith(state: GoalState.waiting) : g),
      ApprovalResolvedEvent(resolved: ApprovalResolved(:final approvalId)) => next.copyWith(
        pending: pending.copyWith(
          approvals: [
            for (final a in pending.approvals)
              if (a.approvalId != approvalId) a,
          ],
        ),
      ),
      QuestionPending(:final question) =>
        next
            .copyWith(pending: pending.copyWith(questions: _put(pending.questions, question, (q) => q.questionId)))
            ._goal(question.goalId, (g) => g.isLive ? g.copyWith(state: GoalState.waiting) : g),
      QuestionResolvedEvent(resolved: QuestionResolved(:final questionId)) => next.copyWith(
        pending: pending.copyWith(
          questions: [
            for (final q in pending.questions)
              if (q.questionId != questionId) q,
          ],
        ),
      ),
      FolderUpdated(:final folder) => next.copyWith(folders: _put(folders, folder, (f) => f.folderId)),
      FolderRemoved(folder: FolderRef(:final folderId)) => next.copyWith(
        folders: [
          for (final f in folders)
            if (f.folderId != folderId) f,
        ],
      ),
      WorktreeUpdated(:final worktree) => next.copyWith(worktrees: _put(worktrees, worktree, (w) => w.worktreeId)),
      WorktreeRemoved(worktree: WorktreeRef(:final worktreeId)) => next.copyWith(
        worktrees: [
          for (final w in worktrees)
            if (w.worktreeId != worktreeId) w,
        ],
      ),
      ParkedUpdated(parked: final p) => next.copyWith(parked: _put(parked, p, (x) => x.pinId)),
      ParkedRemoved(parked: ParkedRef(:final pinId)) => next.copyWith(
        parked: [
          for (final x in parked)
            if (x.pinId != pinId) x,
        ],
      ),
      AgentDialogOpenedEvent(:final opened) => next.copyWith(
        agents: [
          for (final a in agents)
            if (a.agentId == opened.agentId)
              a.copyWith(state: AgentState.blocked, dialog: opened.dialog, stateSince: event.ts)
            else
              a,
        ],
      ),
      AgentDialogResolvedEvent(:final resolved) => next.copyWith(
        agents: [
          for (final a in agents)
            if (a.agentId == resolved.agentId && (a.dialog == null || a.dialog!.dialogId == resolved.dialogId))
              a.copyWith(dialog: null)
            else
              a,
        ],
      ),
      AgentStalledEvent(:final stalled) => next.copyWith(
        agents: [
          for (final a in agents)
            if (a.agentId == stalled.agentId) a.copyWith(state: AgentState.stalled, stateSince: event.ts) else a,
        ],
      ),
      SysopNotifyEvent() => next,
      BoxThemeEvent() => next, // the look, not the state: the app's theme follows it (meta.theme)
      UnknownEvent() => next,
    };
  }

  /// Adds or replaces an agent, keeping tab order, and follows it as the active tab.
  Snapshot _putAgent(Agent agent) {
    final others = [
      for (final a in agents)
        if (a.agentId != agent.agentId) a,
    ];
    return copyWith(
      agents: [...others, agent]..sort((a, b) => a.index.compareTo(b.index)),
      activeAgentId: agent.isActive ? agent.agentId : (activeAgentId == agent.agentId ? null : activeAgentId),
    );
  }

  Snapshot _agentStatus(AgentStatus status) => copyWith(
    agents: [
      for (final a in agents)
        if (a.agentId == status.agentId)
          a.copyWith(
            state: status.state,
            progress: status.progress,
            message: status.message,
            blockedKind: status.blockedKind,
            background: status.background,
            stateSince: status.since ?? a.stateSince,
          )
        else
          a,
    ],
  );

  Snapshot _sysopState(SysopStatus s) => copyWith(
    sysop:
        (sysop ?? Sysop(up: s.up, bus: s.bus, state: s.state, sentence: s.sentence, autonomy: s.autonomy, queueLen: 0))
            .copyWith(
              up: s.up,
              bus: s.bus,
              state: s.state,
              sentence: s.sentence,
              autonomy: s.autonomy,
              queueLen: s.queueLen,
            ),
  );

  /// Changes the sysop, when the box has one (an event about goals on a box without a sysop changes nothing).
  Snapshot _withSysop(Sysop Function(Sysop) change) => sysop == null ? this : copyWith(sysop: change(sysop!));

  /// Changes one goal of the conversation; a goal the state no longer holds (older than the last ones) is left alone.
  Snapshot _goal(String goalId, Goal Function(Goal) change) =>
      _withSysop((s) => s.copyWith(goals: [for (final g in s.goals) g.goalId == goalId ? change(g) : g]));

  static List<Goal> _putGoal(List<Goal> goals, Goal goal) {
    final all = [
      for (final g in goals)
        if (g.goalId != goal.goalId) g,
      goal,
    ];
    return all.length > maxGoals ? all.sublist(all.length - maxGoals) : all;
  }

  /// Replaces the item with [item]'s id where it is, or adds [item] at the end: a step that ends keeps its place.
  static List<T> _put<T>(List<T> items, T item, String Function(T) id) {
    final i = items.indexWhere((x) => id(x) == id(item));
    return i < 0 ? [...items, item] : [...items.sublist(0, i), item, ...items.sublist(i + 1)];
  }
}
