/// What an agent shows, as the screens need it: plain values, no wire types (the screens never see the protocol:
/// 02-project-structure).
enum AgentStatus { idle, working, blocked, done, error, unknown }

/// What the agent is doing now, the first of a card's two axes (the Studio's card-status.js `agentAxis`): it needs
/// you, it failed, it is silent too long, it loads its environment, it works, its answer waits, or nothing.
enum AgentAxis { starting, working, blocked, error, stuck, done, idle }

/// Where the work of a worktree stands, the second axis: files not committed, commits not in its base, a conflict
/// with its base, or everything in its base.
enum WorkKind { changed, unmerged, conflict, merged }

/// A worktree's work, as a card or a row says it.
final class WorkAxis {
  const WorkAxis(this.kind, {this.n = 0, this.base = 'main'});

  final WorkKind kind;

  /// Files changed (changed), or commits ahead of [base] (unmerged, conflict).
  final int n;
  final String base;

  /// card-status.js `workAxis`: uncommitted files first; then commits that cannot merge with conflicting files; then
  /// commits to merge; else everything is in its base.
  static WorkAxis of({
    required int ahead,
    required int uncommitted,
    required bool canMerge,
    required int conflicts,
    required String base,
  }) {
    if (uncommitted > 0) return WorkAxis(WorkKind.changed, n: uncommitted, base: base);
    if (ahead > 0 && !canMerge && conflicts > 0) return WorkAxis(WorkKind.conflict, n: ahead, base: base);
    if (ahead > 0) return WorkAxis(WorkKind.unmerged, n: ahead, base: base);
    return WorkAxis(WorkKind.merged, base: base);
  }

  @override
  bool operator ==(Object other) => other is WorkAxis && other.kind == kind && other.n == n && other.base == base;

  @override
  int get hashCode => Object.hash(kind, n, base);
}

/// The one thing a card asks of you, which a tap on its line does: answer its dialog, read its error, read its
/// answer, resolve its conflict.
enum NextStep { answer, readError, readAnswer, resolve }

/// What a working tab does this second (`agent.pulse`): live, never kept.
final class AgentPulse {
  const AgentPulse({required this.label, this.progress});

  final String label;
  final int? progress;

  @override
  bool operator ==(Object other) => other is AgentPulse && other.label == label && other.progress == progress;

  @override
  int get hashCode => Object.hash(label, progress);
}

/// Visual tone of a structured dialog option.
enum DialogOptionTone { primary, secondary, danger, unknown }

/// One selectable option in an agent's structured L2 dialog.
final class AgentDialogOption {
  const AgentDialogOption({required this.id, required this.label, required this.tone});

  final String id;
  final String label;
  final DialogOptionTone tone;

  @override
  bool operator ==(Object other) =>
      other is AgentDialogOption && other.id == id && other.label == label && other.tone == tone;

  @override
  int get hashCode => Object.hash(id, label, tone);
}

/// A structured L2 dialog currently open in a blocked agent tab.
final class AgentDialog {
  const AgentDialog({
    required this.dialogId,
    required this.title,
    this.detail,
    required this.options,
    this.rawLensFallback = false,
  });

  final String dialogId;
  final String title;
  final String? detail;
  final List<AgentDialogOption> options;
  final bool rawLensFallback;

  bool get isStructured => !rawLensFallback && options.isNotEmpty;

  @override
  bool operator ==(Object other) {
    if (other is! AgentDialog) return false;
    if (other.dialogId != dialogId ||
        other.title != title ||
        other.detail != detail ||
        other.rawLensFallback != rawLensFallback ||
        other.options.length != options.length) {
      return false;
    }
    for (var i = 0; i < options.length; i++) {
      if (other.options[i] != options[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(dialogId, title, detail, rawLensFallback, Object.hashAll(options));
}

/// One tab of the box, for a tile or a row.
final class AgentCard {
  const AgentCard({
    required this.agentId,
    required this.index,
    required this.title,
    required this.sprite,
    required this.kindName,
    required this.isShell,
    required this.status,
    this.progress,
    this.message,
    this.branch,
    this.base,
    this.summary,
    this.blockedKind,
    this.dialog,
    this.stuck = false,
    this.starting = false,
    this.background,
    this.since,
    this.work,
    this.pulse,
  });

  final String agentId;

  /// The tab's position, from 1.
  final int index;
  final String title;

  /// The sprite's id (claude, agy, shell, …).
  final String sprite;

  /// The agent's name as the box calls it (claude, agy), for a screen reader and a tag.
  final String kindName;
  final bool isShell;
  final AgentStatus status;
  final int? progress;
  final String? message;
  final String? branch;

  /// In a worktree: the branch it merges into.
  final String? base;

  /// The sysop's summary of this tab, when it has one.
  final TabSummary? summary;

  /// While blocked: what it waits for, as the program says (`permission`).
  final String? blockedKind;

  /// Structured L2 dialog currently open in this tab, if any.
  final AgentDialog? dialog;

  /// Working, but silent for too long (the box's `stalled`).
  final bool stuck;

  /// Its launcher still prepares its context before the agent starts.
  final bool starting;

  /// While idle: the jobs its last turn left running.
  final int? background;

  /// Since when it is in its state, in the box's time.
  final DateTime? since;

  /// Where the work of its worktree stands, when the box says.
  final WorkAxis? work;

  /// What it does this second, while working.
  final AgentPulse? pulse;

  /// The agent axis (card-status.js `agentAxis`).
  AgentAxis get axis {
    if (status == AgentStatus.blocked) return AgentAxis.blocked;
    if (status == AgentStatus.error) return AgentAxis.error;
    if (stuck) return AgentAxis.stuck;
    if (starting) return AgentAxis.starting;
    if (status == AgentStatus.working) return AgentAxis.working;
    if (status == AgentStatus.done) return AgentAxis.done;
    return AgentAxis.idle;
  }

  /// How far it is: its live pulse's, else its status's.
  int? get shownProgress => pulse?.progress ?? progress;

  /// The one next step its card offers, or null (card-status.js `nextStep`): the agent wins while it needs you; a
  /// finished or idle agent is approached by its work.
  NextStep? get nextStep => switch (axis) {
    AgentAxis.blocked => NextStep.answer,
    AgentAxis.error => NextStep.readError,
    AgentAxis.working || AgentAxis.starting || AgentAxis.stuck => null,
    _ when work?.kind == WorkKind.conflict => NextStep.resolve,
    AgentAxis.done => NextStep.readAnswer,
    AgentAxis.idle => null,
  };

  /// It needs the person now: what a haptic tells them of.
  bool get needsYou => axis == AgentAxis.blocked || axis == AgentAxis.error;

  /// What its second line says: the summary's first sentence when there is one, else its own status message.
  String? get line => summary?.firstSentence ?? message;

  /// Working or blocked: what "2 busy" counts (shells excluded by the caller).
  bool get isBusy => status == AgentStatus.working || status == AgentStatus.blocked;

  Map<String, Object?> toJson() => {
    'agent_id': agentId,
    'index': index,
    'title': title,
    'sprite': sprite,
    'kind_name': kindName,
    'is_shell': isShell,
    'status': status.name,
    if (progress != null) 'progress': progress,
    if (message != null) 'message': message,
    if (branch != null) 'branch': branch,
    if (base != null) 'base': base,
    if (summary != null) 'summary': summary!.toJson(),
    if (blockedKind != null) 'blocked_kind': blockedKind,
    if (stuck) 'stuck': true,
    if (starting) 'starting': true,
    if (background != null) 'background': background,
    if (since != null) 'since': since!.toUtc().toIso8601String(),
  };

  factory AgentCard.fromJson(Map<String, Object?> json) => AgentCard(
    agentId: json['agent_id']! as String,
    index: (json['index']! as num).toInt(),
    title: json['title']! as String,
    sprite: json['sprite']! as String,
    kindName: json['kind_name']! as String,
    isShell: json['is_shell'] == true,
    status: AgentStatus.values.where((s) => s.name == json['status']).firstOrNull ?? AgentStatus.unknown,
    progress: (json['progress'] as num?)?.toInt(),
    message: json['message'] as String?,
    branch: json['branch'] as String?,
    base: json['base'] as String?,
    summary: json['summary'] is Map<String, Object?>
        ? TabSummary.fromJson(json['summary']! as Map<String, Object?>)
        : null,
    blockedKind: json['blocked_kind'] as String?,
    stuck: json['stuck'] == true,
    starting: json['starting'] == true,
    background: (json['background'] as num?)?.toInt(),
    since: json['since'] is String ? DateTime.parse(json['since']! as String).toUtc() : null,
  );

  @override
  bool operator ==(Object other) =>
      other is AgentCard &&
      other.agentId == agentId &&
      other.index == index &&
      other.title == title &&
      other.sprite == sprite &&
      other.status == status &&
      other.progress == progress &&
      other.message == message &&
      other.branch == branch &&
      other.base == base &&
      other.summary == summary &&
      other.blockedKind == blockedKind &&
      other.dialog == dialog &&
      other.stuck == stuck &&
      other.starting == starting &&
      other.background == background &&
      other.since == since &&
      other.work == work &&
      other.pulse == pulse;

  @override
  int get hashCode => Object.hash(
    agentId,
    index,
    title,
    sprite,
    status,
    progress,
    message,
    branch,
    base,
    summary,
    blockedKind,
    dialog,
    stuck,
    starting,
    background,
    since,
    work,
    pulse,
  );
}

/// Whether a summary needs you: going on, it waits for you, it failed, or it finished with something to look at.
enum Attention { none, waiting, failed, review }

/// What made a summary: a turn's end, the work done, a block, a new folder, you asking, the app opening.
enum SummaryCause { turn, done, blocked, cwd, asked, catchup, other }

/// The sysop's summary of a tab (sysop-first-design §3.1): plain sentences, never instructions.
final class TabSummary {
  const TabSummary({
    required this.text,
    required this.attention,
    required this.at,
    required this.cause,
    required this.stale,
  });

  final String text;
  final Attention attention;

  /// When it was written, in the box's time.
  final DateTime at;
  final SummaryCause cause;

  /// Written before the tab went back to work (before your last request): shown dimmed.
  final bool stale;

  /// Its first sentence, for a tile or a row.
  String get firstSentence {
    final m = RegExp(r'^.*?[.!?](?=\s|$)', dotAll: true).firstMatch(text.trim());
    return (m?.group(0) ?? text).trim();
  }

  /// It waits for you, failed or has something to look at: what the conversation tells you of.
  bool get needsYou => attention != Attention.none;

  Map<String, Object?> toJson() => {
    'text': text,
    'attention': attention.name,
    'at': at.toUtc().toIso8601String(),
    'cause': cause.name,
    'stale': stale,
  };

  factory TabSummary.fromJson(Map<String, Object?> json) => TabSummary(
    text: json['text']! as String,
    attention: Attention.values.where((a) => a.name == json['attention']).firstOrNull ?? Attention.none,
    at: DateTime.parse(json['at']! as String).toUtc(),
    cause: SummaryCause.values.where((c) => c.name == json['cause']).firstOrNull ?? SummaryCause.other,
    stale: json['stale'] == true,
  );

  @override
  bool operator ==(Object other) =>
      other is TabSummary &&
      other.text == text &&
      other.attention == attention &&
      other.at == at &&
      other.cause == cause &&
      other.stale == stale;

  @override
  int get hashCode => Object.hash(text, attention, at, cause, stale);
}
