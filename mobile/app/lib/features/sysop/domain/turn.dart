import '../../agents/domain/agent_card.dart';

/// Where a goal came from, as the screens say it (the meta line under your words: `voice · Auth Retry Fix · 09:41`).
enum GoalOrigin { voice, typed, studio, cockpit, cli, agent, schedule, trigger, other }

/// Where a goal is: waiting in the queue, running, held for you (an approval or a question), or ended.
enum GoalPhase { queued, running, waiting, done, failed, stopped, unknown }

/// Why a goal failed (m-v1 1.16 and 1.17), for the screens to say in the person's language; [other] for a failure with
/// no code (its reply says why) or a code this app does not know. [incomplete]: the turn ended without its final reply
/// (it did not finish), which reads as a warning, not an error.
enum GoalFailure {
  lost,
  queueFull,
  serviceStopped,
  diskFull,
  internal,
  brainLogin,
  brainQuota,
  brainOverloaded,
  brainTimeout,
  brainExit,
  brainError,
  incomplete,
  other;

  /// A failure of the sysop's model whose cause passes (quota back, logged in again, not overloaded): once a later goal
  /// works, it reads in the past.
  bool get passes => this == brainQuota || this == brainLogin || this == brainOverloaded;

  /// A failure of the box or the model, not of the run's own work: a timer run that failed so stays a line of its row.
  bool get ofTheBox => this != other;
}

/// The state of one action of the sysop: ✓, ●, ✕.
enum StepMark { done, live, failed }

final class StepLine {
  const StepLine(this.label, this.mark, {this.fn = ''});

  final String label;
  final StepMark mark;

  /// The sysop's function (`run`, `notify`, `ask`…).
  final String fn;
}

enum Risk { low, medium, high, unknown }

/// An action of the sysop held for you: [countdown] runs it when the time is up unless cancelled; otherwise nothing
/// happens until you allow it.
final class HeldAction {
  const HeldAction({
    required this.approvalId,
    required this.countdown,
    required this.risk,
    required this.reasons,
    required this.text,
    this.agentTitle,
    this.deadline,
  });

  final String approvalId;
  final bool countdown;
  final Risk risk;
  final List<String> reasons;
  final String text;

  /// The tab it acts in, by its title; null for the box itself.
  final String? agentTitle;

  /// In the box's time.
  final DateTime? deadline;
}

/// The sysop asks you.
final class SysopQuestion {
  const SysopQuestion({required this.questionId, required this.text, required this.options, this.deadline});

  final String questionId;
  final String text;
  final List<String> options;
  final DateTime? deadline;
}

/// One goal of the conversation: your words, and the sysop's turn on them.
final class Turn {
  const Turn({
    required this.goalId,
    required this.text,
    required this.origin,
    required this.createdAt,
    required this.live,
    required this.steps,
    this.phase = GoalPhase.unknown,
    this.target,
    this.reply,
    this.held,
    this.question,
    this.automationId,
    this.automationName,
    this.automationRun,
    this.quiet = false,
    this.late = false,
    this.failure,
    this.failureUntil,
    this.endedAt,
    this.backAt,
    this.wordsBeforeEnd = false,
  });

  final String goalId;

  /// Your words; for a timer run, its automation's prompt (without the box's `[automation …]` frame).
  final String text;
  final GoalOrigin origin;
  final DateTime createdAt;

  /// Queued, running or held.
  final bool live;

  /// Where it is now, in Activity's words.
  final GoalPhase phase;
  final List<StepLine> steps;

  /// The tab the goal named.
  final AgentCard? target;
  final String? reply;
  final HeldAction? held;
  final SysopQuestion? question;

  /// A timer run: the schedule or trigger that started it.
  final String? automationId;

  /// A timer run (1.15): its schedule's or trigger's name; null from an older box.
  final String? automationName;

  /// A timer run: which run of its automation this is, from 1; null from an older box.
  final int? automationRun;

  /// A timer run that ended with nothing new: one folded line, never a message for you.
  final bool quiet;

  /// A timer run (1.16) that ran late, once, after the sysop was down past its time.
  final bool late;

  /// Why a failed goal failed (1.16); null unless [phase] is failed. With a code the screens word it, and [reply] (the
  /// box's own sentence, in English) is not shown; [GoalFailure.other] keeps [reply] as the reason.
  final GoalFailure? failure;

  /// A quota failure (1.17): when the model has quota again; null when the box did not say.
  final DateTime? failureUntil;

  /// When it ended; null while it goes.
  final DateTime? endedAt;

  /// A failure that [GoalFailure.passes]: when a later goal worked again ("quota back 13:21"); null while it lasts.
  final DateTime? backAt;

  /// Its words were on screen before it failed or stopped: they stay, and the failure is said under them.
  final bool wordsBeforeEnd;

  /// The sentence a timer run sent you (its notify step), without the box's "notified you:"; null when it sent none.
  String? get news {
    for (final s in steps.reversed) {
      if (s.fn == 'notify') {
        final text = s.label.replaceFirst(RegExp(r'^notified you:?\s*'), '').trim();
        return text.isEmpty ? reply ?? '' : text;
      }
    }
    return null;
  }

  /// A step of it failed (the run went on): never folded with runs that said the same.
  bool get hadFailedStep => steps.any((s) => s.mark == StepMark.failed);

  /// This turn, with when the sysop worked again after it failed.
  Turn withBackAt(DateTime? at) => at == null
      ? this
      : Turn(
          goalId: goalId,
          text: text,
          origin: origin,
          createdAt: createdAt,
          live: live,
          steps: steps,
          phase: phase,
          target: target,
          reply: reply,
          held: held,
          question: question,
          automationId: automationId,
          automationName: automationName,
          automationRun: automationRun,
          quiet: quiet,
          late: late,
          failure: failure,
          failureUntil: failureUntil,
          endedAt: endedAt,
          backAt: at,
          wordsBeforeEnd: wordsBeforeEnd,
        );

  /// Started by a schedule or a trigger, not by someone's words: drawn as the sysop's run, never as your bubble.
  bool get isTimerRun => origin == GoalOrigin.schedule || origin == GoalOrigin.trigger;
}
