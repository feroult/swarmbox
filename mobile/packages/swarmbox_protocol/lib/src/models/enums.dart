// The closed sets of the contract (contracts/m-v1/schemas). Each has `unknown`: a value a newer box sends that this app
// does not know reads as `unknown`, never as an error (03 §3.3). The box never sends `unknown` itself.
import 'package:json_annotation/json_annotation.dart';

/// The OSC 7501 state of a tab (agent.schema.json `state`).
enum AgentState { idle, working, blocked, done, error, stalled, unknown }

/// What kind of interactive dialog an agent opened (dialog.schema.json `kind`, 1.6).
enum DialogKind { permission, question, auth, other, unknown }

/// Visual emphasis of a dialog option (dialog.schema.json `options[].style`, 1.6).
enum DialogOptionStyle { primary, secondary, danger, unknown }

/// Fallback strategy when a dialog's options could not be structured (dialog.schema.json `fallback`, 1.6).
enum DialogFallback {
  @JsonValue('raw_lens')
  rawLens,
  unknown,
}

/// Kind of ephemeral activity pulse (frame.schema.json `agent.pulse`, 1.6).
enum PulseKind { edit, shell, test, search, think, other, unknown }

/// Whether a tab's summary needs the person: going on, waits for them, failed, or finished with something to look at.
enum SummaryAttention { none, waiting, failed, review, unknown }

/// What made a summary.
enum SummaryTrigger { turn, done, blocked, cwd, asked, catchup, unknown }

/// Which program runs in a tab: the box's agent ids (`agy` is Antigravity); `other` is one the contract does not name.
enum AgentKind { claude, codex, opencode, agy, shell, other, unknown }

/// The sysop's context of a session, as the Studio labels it.
enum SessionContext { ready, preparing, off, none, unknown }

/// The sysop's context of a repository.
enum RepoContextState { ready, writing, stuck, failed, unknown }

/// How a parked session wakes.
enum ResumeMode {
  /// With its conversation (the agent's resume flag, such as `--continue`).
  @JsonValue('continue')
  withConversation,
  fresh,
  unknown,
}

/// The state of one action of a goal.
enum StepState { running, ok, failed, unknown }

/// Where a goal came from.
enum GoalSource {
  app,
  @JsonValue('app.voice')
  appVoice,
  @JsonValue('app.explain')
  appExplain,
  web,
  panel,
  cockpit,
  voice,
  cli,
  agent,
  schedule,
  trigger,
  other,
  unknown,
}

/// The state of a goal; `waiting` is held for an approval or a question.
enum GoalState { queued, running, waiting, done, failed, stopped, unknown }

/// How an action is held: `approval` waits for Allow; `countdown` runs when its time is up unless cancelled.
enum ApprovalMode { approval, countdown, unknown }

enum Risk { low, medium, high, unknown }

enum ApprovalState { pending, allowed, cancelled, expired, unknown }

enum QuestionState { pending, answered, expired, unknown }

/// The sysop's state: `approval` is the Studio's `allow?`, `countdown` its `sending`.
enum SysopState { off, idle, queued, working, approval, countdown, done, stopped, failed, unknown }

/// What the sysop may do alone.
enum Autonomy {
  @JsonValue('confirm-all')
  confirmAll,
  @JsonValue('confirm-risky')
  confirmRisky,
  auto,
  @JsonValue('full-auto')
  fullAuto,
  unknown,
}

/// The sysop's connection to the bus.
enum BusState { connected, down, stopped, unknown }

/// Who caused an event.
enum OriginSource { box, sysop, app, unknown }

/// Why the box asks the app to reload from the snapshot.
enum ResetReason {
  @JsonValue('too_old')
  tooOld,
  @JsonValue('new_epoch')
  newEpoch,
  unknown,
}

/// What the app tells the box about itself, for the push dispatcher.
enum PresenceState { foreground, background, unknown }

/// Urgency level of a `sysop.notify` event (event.schema.json, 1.6).
enum NotifyLevel { ok, warn, urgent, unknown }

/// Attention engine severity tier of a `sysop.notify` event (event.schema.json, 1.6).
enum AttentionSeverity { p0, p1, p2, unknown }

/// Item kind in `GET /m/v1/briefing` (briefing.schema.json, 1.6).
enum BriefingItemKind { approval, question, dialog, blocked, stalled, error, done, working, unknown }
