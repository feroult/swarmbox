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

/// What a path is (file.schema.json `kind`, 1.9): a FIFO, a socket or a device is `other`.
enum FileKind { dir, file, other, unknown }

/// How the viewer shows a file, by its extension (file.schema.json `category`, 1.9).
enum FileCategory { dir, image, markdown, html, pdf, video, audio, json, code, binary, unknown }

/// How a text file's bytes were read (file-text.schema.json `encoding`, 1.9).
enum TextEncoding {
  @JsonValue('utf-8')
  utf8,
  unknown,
}

/// A dev server's health when the box probed it (preview-list.schema.json `state`, 1.9): `listening` accepts but
/// answered no HTTP in time.
enum PreviewState { up, listening, down, unknown }

/// The span of a usage report (usage-report.schema.json `period`, 1.9).
enum UsagePeriod {
  @JsonValue('24h')
  day,
  @JsonValue('7d')
  week,
  @JsonValue('30d')
  month,
  all,
  unknown,
}

/// What one point of a usage report's series covers (1.9).
enum UsageBucket { hour, day, week, unknown }

/// Why a worktree's Merge is not offered, besides conflicts (worktree-detail.schema.json `merge_block`, 1.9).
enum MergeBlock {
  @JsonValue('base_missing')
  baseMissing,
  @JsonValue('detached_head')
  detachedHead,
  @JsonValue('base_checked_out_elsewhere')
  baseCheckedOutElsewhere,
  unknown,
}

/// How a file changed against the base (worktree-detail.schema.json `files[].status`, 1.9).
enum FileChange {
  added,
  modified,
  deleted,
  renamed,
  copied,
  @JsonValue('type_changed')
  typeChanged,
  unknown,
}

/// The state of a repository's push (push-job.schema.json, 1.9).
enum PushState {
  pushing,
  pushed,
  @JsonValue('push_failed')
  pushFailed,
  unknown,
}

/// What a running push does: the pre-push hook runs, or git sends (1.9).
enum PushPhase { hook, send, unknown }

/// How a worktree took its base's new commits (worktree-sync-result.schema.json `mode`, 1.9).
enum SyncMode { merge, rebase, unknown }

/// The language the box's people chose for the Studio (meta.schema.json `ui_language`, 1.9): `auto` lets each
/// device show its own.
enum UiLanguage {
  auto,
  @JsonValue('en-US')
  enUs,
  @JsonValue('pt-BR')
  ptBr,
  unknown,
}

/// A theme family of the Studio and the cockpit (common.schema.json `theme`, 1.12): what the box's people chose to look
/// at; the app shows it in the phone's own dark or light mode.
enum BoxTheme {
  catppuccin,
  @JsonValue('purple-glow')
  purpleGlow,
  @JsonValue('tokyo-night')
  tokyoNight,
  nord,
  @JsonValue('rose-pine')
  rosePine,
  unknown,
}

/// An action on a repository's main checkout (repo-main-request.schema.json `action`, 1.10).
enum RepoMainAction {
  commit,
  verify,
  @JsonValue('verify_and_push')
  verifyAndPush,
  push,
  @JsonValue('fix_push')
  fixPush,
  @JsonValue('undo_merge')
  undoMerge,
  unknown;

  /// Loses work (main's merge commit), so the person confirms it and the box refuses it without `confirm: true`.
  bool get destructive => this == undoMerge;
}

/// Why Merge all queued or refused a worktree (merge-all-result.schema.json `reason`, 1.10).
enum MergeAllReason {
  @JsonValue('waits_for_commit')
  waitsForCommit,
  uncommitted,
  @JsonValue('nothing_to_merge')
  nothingToMerge,
  blocked,
  conflict,
  @JsonValue('not_tried')
  notTried,
  unknown,
}

/// Where a new session in a repository works (box-settings.schema.json `worktree_mode`, 1.12): ask each time, in a
/// new worktree, or in the same folder.
enum WorktreeMode {
  ask,
  @JsonValue('new')
  newWorktree,
  @JsonValue('same')
  sameFolder,
  unknown,
}
