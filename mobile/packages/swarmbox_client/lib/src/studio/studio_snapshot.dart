import 'package:swarmbox_protocol/swarmbox_protocol.dart';

/// The Web Studio's own snapshot (what `buildSnapshot()` sends on `/ws/events`), read into the contract's [Snapshot].
///
/// A bridge for previews against a real box before `/m/v1` exists (mobile/docs/plan.md, D-l): the Studio's JSON is
/// internal and changes with it, which is why the façade exists, so this is read-only and replaced by `/m/v1` in
/// wave 3. Its output is valid against the contract (tested), so the screens cannot tell the difference.
///
/// The Studio keeps no journal: every message is the whole state. [counter] numbers them in the epoch `studio`, so a
/// newer state is a higher seq.
Snapshot studioSnapshot(Map<String, Object?> s, {required int counter, required DateTime now}) {
  final home = _str(s['home']);
  final sysop = _map(s['sysop']);
  final context = _map(sysop?['context']);
  final sessions = _map(context?['sessions']) ?? const {};
  final contextRepos = _list(context?['repos']);
  final repoStatuses = _map(s['repo_statuses']) ?? const {};
  final active = _str(s['active']);
  final head = Seq(_epoch, counter);

  final folders = <String, Folder>{};
  String folderFor({String? repoRoot, String? repoName, String? branch, required String cwd}) {
    final key = repoRoot != null ? 'repo:$repoRoot' : 'dir:$cwd';
    final id = _folderId(key);
    if (!folders.containsKey(id)) {
      final status = repoRoot == null ? null : _map(repoStatuses[repoRoot]);
      final ctx = repoName == null
          ? null
          : contextRepos.map(_map).nonNulls.where((r) => r['repo'] == repoName).firstOrNull;
      folders[id] = Folder(
        folderId: id,
        name: repoName ?? _basename(cwd),
        path: _homeRelative(repoRoot ?? cwd, home),
        git: repoRoot != null,
        branch: _str(status?['branch']) ?? branch,
        uncommitted: _int(status?['uncommitted_count']),
        ahead: _int(status?['ahead_origin']),
        behind: _int(status?['behind_origin']),
        upstream: _nonEmpty(_str(status?['upstream'])),
        context: ctx == null
            ? null
            : RepoContext(
                state: switch (ctx['state']) {
                  'ready' => RepoContextState.ready,
                  'writing' => RepoContextState.writing,
                  'stuck' => RepoContextState.stuck,
                  'failed' => RepoContextState.failed,
                  _ => RepoContextState.unknown,
                },
                writtenAt: ctx['state'] == 'ready' ? _ms(ctx['at']) : null,
              ),
      );
    }
    return id;
  }

  final agents = <Agent>[];
  for (final (i, t) in _list(s['terminals']).map(_map).nonNulls.indexed) {
    final address = _str(t['address']);
    if (address == null) continue;
    final labels = _map(t['labels']) ?? const {};
    final status = _map(t['status']);
    final foreground = _map(t['foreground']);
    final repo = _map(t['repo']);
    final cwd = _str(foreground?['cwd']) ?? _str(t['cwd']) ?? home ?? '/';
    final state = switch (status?['state']) {
      'working' => AgentState.working,
      'blocked' => AgentState.blocked,
      'done' => AgentState.done,
      'error' => AgentState.error,
      _ => AgentState.idle, // a terminal that reported nothing is idle (agent.schema.json)
    };
    final worktreeBranch = _str(labels['swarmbox.branch']);
    final session = _map(sessions[address]);
    agents.add(
      Agent(
        agentId: address,
        index: i + 1,
        title: _nonEmpty(_str(labels['swarmbox.title'])) ?? _nonEmpty(_str(t['title'])) ?? _str(t['name']) ?? address,
        kind: _kind(t, status, foreground, labels),
        state: state,
        progress: _int(status?['progress'])?.clamp(0, 100),
        message: _nonEmpty(_str(status?['msg'])),
        blockedKind: state == AgentState.blocked ? _nonEmpty(_str(status?['kind'])) : null,
        background: state == AgentState.idle ? _background(status?['background']) : null,
        program: _nonEmpty(_str(foreground?['name'])),
        cwd: _homeRelative(cwd, home),
        folderId: folderFor(
          repoRoot: _str(repo?['root']),
          repoName: _str(repo?['name']),
          branch: _str(repo?['branch']),
          cwd: cwd,
        ),
        branch: _nonEmpty(_str(repo?['branch'])),
        worktree: labels['swarmbox.worktree'] != null && worktreeBranch != null
            ? AgentWorktree(branch: worktreeBranch, base: _str(labels['swarmbox.base']) ?? 'main')
            : null,
        context: session == null
            ? null
            : session['off'] == true
            ? SessionContext.off
            : session['waiting'] == true
            ? SessionContext.preparing
            : (session['context'] != null && session['context'] != false && session['context'] != '')
            ? SessionContext.ready
            : SessionContext.none,
        isActive: address == active,
        stateSince: _ms(t['status_ms']),
        pinId: _pinId(labels['swarmbox.pin_id']),
      ),
    );
  }

  final worktrees = [
    for (final w in _list(s['worktrees']).map(_map).nonNulls)
      if (_str(w['id']) != null && _str(w['branch']) != null)
        Worktree(
          worktreeId: _str(w['id'])!,
          folderId: folderFor(
            repoRoot: _str(w['repo_root']),
            repoName: _str(w['repo_name']),
            cwd: _str(w['repo_root']) ?? '/',
          ),
          branch: _str(w['branch'])!,
          base: _str(w['base']) ?? 'main',
          ahead: _int(w['ahead']) ?? 0,
          uncommitted: _int(w['uncommitted_count']) ?? 0,
          canMerge: w['can_merge'] == true,
          conflicts: _list(w['conflict_files']).length,
          createdAt: _seconds(w['created_at']) ?? now,
        ),
  ];

  final parked = [
    for (final p in _list(s['pins']).map(_map).nonNulls)
      if (p['parked'] == true && _pinId(p['id']) != null)
        () {
          final wt = _map(p['worktree']);
          final cwd = _str(p['cwd']) ?? home ?? '/';
          final agent = _str(p['agent']);
          return Parked(
            pinId: _pinId(p['id'])!,
            title: _nonEmpty(_str(p['title'])) ?? agent ?? 'session',
            kind: _kindOf(agent) ?? AgentKind.shell,
            cwd: _homeRelative(cwd, home),
            folderId: folders.values.where((f) => f.path == _homeRelative(cwd, home)).firstOrNull?.folderId,
            resume: p['resume'] == 'fresh' ? ResumeMode.fresh : ResumeMode.withConversation,
            missingCwd: p['missing_cwd'] == true,
            worktree: wt == null || _str(wt['branch']) == null
                ? null
                : AgentWorktree(branch: _str(wt['branch'])!, base: _str(wt['base']) ?? 'main'),
          );
        }(),
  ];

  return Snapshot(
    serverTime: now,
    seq: head,
    epoch: _epoch,
    headSeq: head,
    activeAgentId: agents.any((a) => a.agentId == active) ? active : null,
    agents: agents,
    folders: folders.values.toList(),
    worktrees: worktrees,
    parked: parked,
    sysop: sysop == null ? null : _sysop(sysop, agents),
    pending: _pending(sysop, agents),
  );
}

const _epoch = 'studio';

Sysop _sysop(Map<String, Object?> s, List<Agent> agents) {
  final settings = _map(s['settings']) ?? const {};
  return Sysop(
    up: s['up'] == true,
    bus: switch (s['bus']) {
      'connected' => BusState.connected,
      'down' => BusState.down,
      'stopped' => BusState.stopped,
      _ => BusState.unknown,
    },
    state: switch (s['state']) {
      'off' => SysopState.off,
      'idle' => SysopState.idle,
      'queued' => SysopState.queued,
      'working' => SysopState.working,
      'allow?' => SysopState.approval,
      'sending' => SysopState.countdown,
      'done' => SysopState.done,
      'stopped' => SysopState.stopped,
      'failed' => SysopState.failed,
      _ => SysopState.unknown,
    },
    sentence: _truncate(_str(s['sentence']) ?? '', 160),
    autonomy: switch (settings['autonomy']) {
      'confirm-all' => Autonomy.confirmAll,
      'confirm-risky' => Autonomy.confirmRisky,
      'auto' => Autonomy.auto,
      'full-auto' => Autonomy.fullAuto,
      _ => Autonomy.unknown,
    },
    queueLen: _int(s['queue_len']) ?? 0,
    goals: [
      for (final t in _list(s['turns']).map(_map).nonNulls)
        if (_str(t['id']) != null) _goal(t, agents),
    ].takeLast(15),
  );
}

Goal _goal(Map<String, Object?> t, List<Agent> agents) {
  final id = _str(t['id'])!;
  final actions = _list(t['actions']).map(_map).nonNulls.toList();
  final running = t['running'] == true;
  final target = _str(t['live_target']);
  return Goal(
    goalId: id,
    text: _nonEmpty(_str(t['prompt'])) ?? _nonEmpty(_str(t['ui_label'])) ?? '…',
    source: switch (t['source']) {
      'web' => GoalSource.web,
      'panel' => GoalSource.panel,
      'cockpit' => GoalSource.cockpit,
      'voice' => GoalSource.voice,
      'cli' => GoalSource.cli,
      'agent' => GoalSource.agent,
      'schedule' => GoalSource.schedule,
      'trigger' => GoalSource.trigger,
      _ => GoalSource.other,
    },
    targetAgentId: agents.any((a) => a.agentId == target) ? target : null,
    automationId: _nonEmpty(_str(t['automation'])),
    state: switch (t['state']) {
      'queued' => GoalState.queued,
      'running' => GoalState.running,
      'waiting_approval' => GoalState.waiting,
      'done' => GoalState.done,
      'stopped' => GoalState.stopped,
      'failed' => GoalState.failed,
      _ => running ? GoalState.running : GoalState.unknown,
    },
    createdAt: _ms(t['started']) ?? DateTime.utc(1970),
    endedAt: _ms(t['ended']),
    reply: _nonEmpty(_str(t['reply'])),
    steps: [
      for (final (i, a) in actions.indexed)
        Step(
          stepId: '$id.${i + 1}',
          goalId: id,
          fn: _fn(_str(a['fn'])),
          label: _nonEmpty(_str(a['label'])) ?? _str(a['fn']) ?? 'step',
          state: a['ok'] == true
              ? StepState.ok
              : a['ok'] == false
              ? StepState.failed
              : (running && i == actions.length - 1 ? StepState.running : StepState.ok),
          at: _ms(a['ts']) ?? DateTime.utc(1970),
        ),
    ],
  );
}

Pending _pending(Map<String, Object?>? s, List<Agent> agents) {
  if (s == null) return const Pending();
  final p = _map(s['pending']);
  final q = _map(s['question']);
  final goalId = _str(s['goal_id']);
  String? tab(Object? v) => agents.any((a) => a.agentId == v) ? v! as String : null;
  return Pending(
    approvals: [
      if (p != null && _str(p['id']) != null && goalId != null)
        Approval(
          approvalId: _str(p['id'])!,
          goalId: goalId,
          agentId: tab(p['tab']),
          mode: p['mode'] == 'veto' ? ApprovalMode.countdown : ApprovalMode.approval,
          risk: switch (p['risk']) {
            'low' => Risk.low,
            'medium' => Risk.medium,
            'high' => Risk.high,
            _ => Risk.unknown,
          },
          reasons: [for (final r in _list(p['reasons']).take(8)) ?_nonEmpty(_str(r))],
          action: 'run', // the gateway's snapshot drops the action's kind; /m/v1 carries it (B2)
          text: _nonEmpty(_str(p['text'])) ?? '…',
          deadline: _seconds(p['deadline']),
          state: ApprovalState.pending,
        ),
    ],
    questions: [
      if (q != null && _str(q['id']) != null)
        Question(
          questionId: _str(q['id'])!,
          goalId: _str(q['goal']) ?? goalId ?? 'goal',
          text: _nonEmpty(_str(q['question'])) ?? '…',
          options: () {
            final options = [for (final o in _list(q['options'])) ?_nonEmpty(_str(o))];
            return options.length == 1 || options.length > 4 ? <String>[] : options;
          }(),
          deadline: _seconds(q['deadline']),
          state: QuestionState.pending,
        ),
    ],
  );
}

/// The agent a terminal runs, as the Studio detects it (agents.mjs detectAgent): its status's app, then its
/// foreground process, then its swarmbox.agent label unless it is a bare shell.
AgentKind _kind(
  Map<String, Object?> t,
  Map<String, Object?>? status,
  Map<String, Object?>? foreground,
  Map<String, Object?> labels,
) {
  final fromStatus = _kindOf(_str(status?['app']));
  if (fromStatus != null && fromStatus != AgentKind.shell) return fromStatus;
  final fg = _str(foreground?['name']);
  final fromForeground = _kindOf(fg);
  if (fromForeground != null && fromForeground != AgentKind.shell && fromForeground != AgentKind.other) {
    return fromForeground;
  }
  final argv = _list(t['argv']);
  final bareShell = argv.length <= 2 && (fg == null || _shells.contains(fg));
  if (!bareShell) {
    final fromLabel = _kindOf(_str(labels['swarmbox.agent']));
    if (fromLabel != null) return fromLabel;
  }
  return AgentKind.shell;
}

const _shells = {'bash', 'sh', 'zsh', 'fish', 'dash', 'busybox'};

AgentKind? _kindOf(String? id) => switch (id) {
  null || '' => null,
  'claude' || 'claude-code' => AgentKind.claude,
  'codex' => AgentKind.codex,
  'opencode' => AgentKind.opencode,
  'agy' || 'antigravity' => AgentKind.agy,
  'shell' || 'yolo' => AgentKind.shell,
  _ when _shells.contains(id) => AgentKind.shell,
  _ => AgentKind.other,
};

/// A stable folder id for a path (03 §3.1): two hashes of 32 bits, safe on the web (no 64-bit integers).
String _folderId(String key) {
  var a = 5381, b = 52711;
  for (final c in key.codeUnits) {
    a = (a * 33 + c) % 0x100000000;
    b = (b * 31 + c) % 0x100000000;
  }
  return 'f_${a.toRadixString(16).padLeft(8, '0')}${b.toRadixString(16).padLeft(8, '0')}';
}

String _homeRelative(String path, String? home) {
  if (home != null && home.isNotEmpty) {
    if (path == home) return '~';
    if (path.startsWith('$home/')) return '~${path.substring(home.length)}';
  }
  return path.startsWith('/') ? path : '/$path';
}

String _basename(String path) {
  final parts = path.split('/').where((p) => p.isNotEmpty);
  return parts.isEmpty ? '/' : parts.last;
}

String _fn(String? fn) {
  final clean = (fn ?? 'step').toLowerCase().replaceAll(RegExp('[^a-z0-9_]'), '_');
  return RegExp('^[a-z]').hasMatch(clean) ? clean : 'step';
}

String? _pinId(Object? v) => v is String && RegExp(r'^p_[0-9a-f]{6}$').hasMatch(v) ? v : null;

String _truncate(String s, int max) => s.length <= max ? s : '${s.substring(0, max - 1)}…';

String? _str(Object? v) => v is String ? v : null;

String? _nonEmpty(String? s) => s == null || s.trim().isEmpty ? null : s;

int? _int(Object? v) => v is num ? v.round() : null;

/// How many things an idle agent's turn left running (the Studio's `status.background`), or null for none.
int? _background(Object? v) => v is int && v > 0 ? v : null;

Map<String, Object?>? _map(Object? v) => v is Map<String, Object?> ? v : null;

List<Object?> _list(Object? v) => v is List<Object?> ? v : const [];

DateTime? _ms(Object? v) => v is num && v > 0 ? DateTime.fromMillisecondsSinceEpoch(v.round(), isUtc: true) : null;

DateTime? _seconds(Object? v) =>
    v is num && v > 0 ? DateTime.fromMillisecondsSinceEpoch((v * 1000).round(), isUtc: true) : null;

extension<T> on List<T> {
  List<T> takeLast(int n) => length <= n ? this : sublist(length - n);
}
