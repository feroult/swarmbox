/// The sysop's activity (m-v1 1.14, `sysop.activity`), as plain values: what it did by itself, the schedules and
/// triggers it runs, and the notes it keeps across conversations (mobile plan M88, the Studio's Events tab).
library;

/// What kind of thing the sysop did by itself.
enum SysopEventKind { autoname, autocontext, notify, automation, other }

/// How much a notification of the sysop asks for attention.
enum SysopNotifyLevel { ok, warn, urgent }

/// One thing the sysop did by itself: renamed a tab, wrote a repository's context, notified you, ran an automation.
final class SysopEvent {
  const SysopEvent({
    required this.id,
    required this.kind,
    required this.at,
    required this.text,
    this.agentId,
    this.repo,
    this.phase,
    this.level,
    this.automationId,
    this.error,
    this.took,
  });

  final String id;
  final SysopEventKind kind;
  final DateTime at;

  /// The box's words for it: the new name (`old → new`), the sysop's message, the automation it ran.
  final String text;
  final String? agentId;
  final String? repo;

  /// Where a context write or an automation run got: `started`, `made`, `failed`; `fired`, `skipped`, `ended`.
  final String? phase;
  final SysopNotifyLevel? level;
  final String? automationId;
  final String? error;
  final Duration? took;

  /// A context write or a run that went wrong (shown in the danger colour).
  bool get failed => error != null || phase == 'failed';
}

/// Whether an automation runs on a schedule or when something happens.
enum AutomationKind { schedule, trigger }

/// Where an automation is in its life.
enum AutomationState { active, paused, ended }

/// Who paused an automation: you in the Studio, the sysop, the phone, or the sysop's model out of quota (it resumes by
/// itself).
enum AutomationPausedBy { user, sysop, phone, brain }

/// What can be done to an automation; [restore] undoes a cancel within 10 minutes (offered only right after it).
enum AutomationAction {
  pause,
  resume,
  cancel,
  restore;

  /// Cancelling ends it for good: the person confirms it first.
  bool get destructive => this == cancel;
}

/// One schedule or trigger the sysop runs.
final class Automation {
  const Automation({
    required this.id,
    required this.kind,
    required this.state,
    required this.description,
    required this.prompt,
    required this.runs,
    this.nextAt,
    this.lastAt,
    this.endedAt,
    this.agentId,
    this.why,
    this.name,
    this.about,
    this.pausedBy,
    this.maxRuns,
    this.failedRuns = 0,
  });

  final String id;
  final AutomationKind kind;
  final AutomationState state;

  /// When it runs, in the sysop's words ("every day at 9:00").
  final String description;

  /// What it asks the sysop each time.
  final String prompt;
  final int runs;
  final DateTime? nextAt;
  final DateTime? lastAt;
  final DateTime? endedAt;

  /// The agent a trigger watches.
  final String? agentId;

  /// Why it ended.
  final String? why;

  /// Its short name (1.17); null from an older box, or for one without a name.
  final String? name;

  /// What it does, in one plain line of the box language (1.17).
  final String? about;

  /// Who paused it; null unless paused (or from an older box).
  final AutomationPausedBy? pausedBy;

  /// How many runs it makes before it ends.
  final int? maxRuns;

  /// Its runs that failed for a reason of the box (they do not count toward [maxRuns]).
  final int failedRuns;

  /// What the screens call it: its name, else when it runs.
  String get title => name ?? description;

  /// The actions it offers now: none once it ended.
  List<AutomationAction> get actions => switch (state) {
    AutomationState.active => const [AutomationAction.pause, AutomationAction.cancel],
    AutomationState.paused => const [AutomationAction.resume, AutomationAction.cancel],
    AutomationState.ended => const [],
  };
}

/// One note the sysop keeps across conversations.
final class SysopNote {
  const SysopNote({required this.name, required this.preview, required this.updatedAt});

  final String name;
  final String preview;
  final DateTime updatedAt;
}

/// The three lists of the Activity view, read together.
final class SysopActivity {
  const SysopActivity({required this.events, required this.automations, required this.notes});

  /// Newest first.
  final List<SysopEvent> events;

  /// Active, then paused, then just ended (the box's order).
  final List<Automation> automations;

  /// By name.
  final List<SysopNote> notes;

  /// The repositories the events name, in the order they first appear (newest first).
  List<String> get repos => [
    ...{
      for (final e in events)
        if (e.repo != null) e.repo!,
    },
  ];

  bool get isEmpty => events.isEmpty && automations.isEmpty && notes.isEmpty;
}
