import 'dart:async';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'fake_box.dart';

/// Keeps the design's box alive for the demo mode: on each [beat], Auth Retry Fix runs its tests a little further, and
/// when they pass it starts again, so the screens show live work; and the sysop answers what was asked of it with a
/// look at the box (its tabs, what they say, a file and a web page), so its words can be seen. The caller owns the clock (a timer in the app, a
/// plain loop in tests).
///
/// The box's own words follow [language], as the story's do (M83, M93): `pt` for Brazilian Portuguese, else English.
/// The sysop's line, the tabs' summaries and messages, the goal and its steps, the held approval's reasons and the
/// briefing are said in it; commands, paths and code stay as they are. [voice] says them again after a change of the
/// app's language (the app calls it often; it changes nothing when every line already speaks it).
class DemoScript {
  DemoScript(this.box, {String Function()? language}) : _language = language ?? _english {
    voice();
  }

  static String _english() => 'en';

  final FakeBox box;
  final String Function() _language;

  bool get _pt => _language() == 'pt';

  /// [en], or [pt] when the box speaks Portuguese.
  String _t(String en, String pt) => _pt ? pt : en;

  /// How far each beat moves the tests.
  static const step = 4;

  static const _agentId = 't1';
  static const _tests = 142;

  int _beats = 0;

  /// One beat of the demo; returns the events it caused.
  List<BoxEvent> beat() {
    _beats++;
    return [..._answer(), ..._work(), ...voice()];
  }

  /// The box's words that are not in the app's language now, said again in it; returns the events it caused (none
  /// when every line already speaks it).
  List<BoxEvent> voice() {
    final pt = _pt;
    String say(String text) => DemoVoice.say(text, pt: pt);
    final s = box.snapshot;
    final events = <BoxEvent>[];
    final sysop = s.sysop;
    if (sysop != null && say(sysop.sentence) != sysop.sentence) events.add(box.setSysop(sentence: say(sysop.sentence)));
    for (final a in s.agents) {
      final message = a.message == null ? null : say(a.message!);
      final summary = a.summary == null ? null : say(a.summary!.text);
      if (message == a.message && summary == a.summary?.text) continue;
      events.add(
        box.emit(
          EventData.agentUpdated(
            a.copyWith(
              message: message,
              summary: a.summary?.copyWith(text: summary!),
            ),
          ),
          subject: EventSubject(agentId: a.agentId),
          origin: const EventOrigin(source: OriginSource.sysop),
        ),
      );
    }
    final goals = sysop?.goals ?? const <Goal>[];
    for (final (i, g) in goals.indexed) {
      // A goal is said again in its place only when it is the last (goal.created puts it at the end).
      if (i == goals.length - 1 && say(g.text) != g.text) {
        events.add(
          box.emit(
            EventData.goalCreated(g.copyWith(text: say(g.text))),
            subject: EventSubject(goalId: g.goalId),
          ),
        );
      }
      for (final st in g.steps) {
        if (say(st.label) != st.label) events.add(box.step(st.copyWith(label: say(st.label))));
      }
    }
    for (final ap in s.pending.approvals) {
      final reasons = [for (final r in ap.reasons) say(r)];
      if (!_same(reasons, ap.reasons)) events.add(box.hold(ap.copyWith(reasons: reasons)));
    }
    return events;
  }

  static bool _same(List<String> a, List<String> b) =>
      a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

  /// [briefing] in the box's language: its headline and the titles of what it names.
  Briefing voiceBriefing(Briefing briefing) {
    final pt = _pt;
    String say(String text) => DemoVoice.say(text, pt: pt);
    BriefingItem item(BriefingItem i) =>
        i.copyWith(title: say(i.title), detail: i.detail == null ? null : say(i.detail!));
    return briefing.copyWith(
      headline: DemoVoice.headline(briefing.headline, pt: pt),
      needsYou: [for (final i in briefing.needsYou) item(i)],
      completed: [for (final i in briefing.completed) item(i)],
      working: [for (final i in briefing.working) item(i)],
    );
  }

  /// The goals the app sent and the sysop has not taken yet, answered.
  List<BoxEvent> _answer() => [
    for (final g in box.snapshot.sysop?.goals ?? const <Goal>[])
      if (g.state == GoalState.queued && !box.keptQueued.contains(g.goalId))
        box.endGoal(g.goalId, GoalState.done, reply: _look()),
  ];

  /// The sysop's look at the box: each tab by name and id, with its summary or what it is doing.
  String _look() {
    final pt = _pt;
    final lines = [
      for (final a in box.snapshot.agents)
        '- **${a.title}** (${a.agentId}): ${DemoVoice.say(a.summary?.text ?? _stateWord(a.state), pt: pt)}',
    ];
    return _t(
      'Here is the box now:\n${lines.join('\n')}\n\n'
          'The service is described in ~/shop-api/README.md, and the guide is at https://swarmbox.dev/docs.',
      'A box agora:\n${lines.join('\n')}\n\n'
          'O serviço está descrito em ~/shop-api/README.md, e o guia está em https://swarmbox.dev/docs.',
    );
  }

  String _stateWord(AgentState state) => _pt
      ? switch (state) {
          AgentState.working => 'trabalhando',
          AgentState.blocked => 'bloqueada',
          AgentState.done => 'pronta',
          AgentState.error => 'com erro',
          AgentState.stalled => 'travada',
          _ => 'parada',
        }
      : state.name;

  List<BoxEvent> _work() {
    final agent = box.snapshot.agents.where((a) => a.agentId == _agentId).firstOrNull;
    if (agent == null) return const [];
    final progress = agent.progress ?? 0;
    if (agent.state == AgentState.done) {
      final restarted = box.setStatus(_agentId, AgentState.working, progress: 0, message: _running(0));
      // Its pulse from the first beat of the new run, so the card's line never falls back to the summary (M83).
      _pulse(0);
      return [restarted];
    }
    if (progress + step >= 100) {
      // The turn ended: the sysop sums it up (sysop-first-design §3.2).
      final done = box.setStatus(
        _agentId,
        AgentState.done,
        message: _t('$_tests of $_tests passed', '$_tests de $_tests passaram'),
      );
      final summary = box.setSummary(
        _agentId,
        AgentSummary(
          text: _t(
            'Ran the retry tests: all $_tests pass after the expiry fix. The diff is ready for review.',
            'Rodou os testes de retry: os $_tests passam depois da correção da expiração. O diff está pronto para '
                'revisão.',
          ),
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
    _pulse(next);
    return [status];
  }

  void _pulse(int progress) => box.pulse(
    _agentId,
    PulseKind.test,
    'pytest -q (${(_tests * progress / 100).round()}/$_tests)',
    progress: progress,
  );

  /// How many beats ran.
  int get beats => _beats;

  String _running(int progress) {
    final ran = (_tests * progress / 100).round();
    return _t('pytest -q · $ran of $_tests', 'pytest -q · $ran de $_tests');
  }
}

/// The demo box's own words in English and in Brazilian Portuguese (M93): the design box's lines (from the contract's
/// example), the lines the demo box makes, and their templates. [say] turns a line into either language; a line it
/// does not know stays as it is (a command, a path, a person's words).
abstract final class DemoVoice {
  /// [text] in Portuguese when [pt], else in English.
  static String say(String text, {required bool pt}) => _say(text, pt: pt, lines: _lines);

  static String _say(String text, {required bool pt, required List<_Line> lines}) {
    for (final line in lines) {
      final m = (pt ? line.en : line.pt).firstMatch(text);
      if (m == null) continue;
      var out = pt ? line.ptText : line.enText;
      for (var g = 1; g <= m.groupCount; g++) {
        out = out.replaceAll('{$g}', _say(m.group(g)!, pt: pt, lines: lines));
      }
      return out;
    }
    return text;
  }

  /// A briefing's headline ("2 need you · 1 done") in Portuguese when [pt].
  static String headline(String text, {required bool pt}) =>
      text.split(' · ').map((part) => _say(part, pt: pt, lines: _headline)).join(' · ');

  /// The parts of a briefing's headline (FakeBox.briefing), apart: "… done" must not catch a tab's message.
  static final _headline = <_Line>[
    _Line('1 need you', '1 precisa de você'),
    _Line('{1} need you', '{1} precisam de você'),
    _Line('1 done', '1 pronta'),
    _Line('{1} done', '{1} prontas'),
    _Line('{1} working', '{1} trabalhando'),
    _Line('1 worktree ready', '1 worktree pronta'),
    _Line('{1} worktrees ready', '{1} worktrees prontas'),
    _Line('All quiet', 'Tudo calmo'),
  ];

  static final _lines = <_Line>[
    // The design box (contracts/m-v1/examples/snapshot/the-design-box.json and FakeBox.design).
    _Line('waiting for you: allow in {1}?', 'esperando você: permitir em {1}?'),
    _Line(
      'Fix the failing auth test and get the build green',
      'Corrigir o teste de auth que falha e deixar o build verde',
    ),
    _Line('read {1} · 1 failing test', 'ler {1} · 1 teste falhando'),
    _Line('run {1} · fix tests/test_auth…', 'rodar {1} · corrigir tests/test_auth…'),
    _Line('read {1} · pg_config not found', 'ler {1} · pg_config não encontrado'),
    _Line('run {1} · waiting for you', 'rodar {1} · esperando você'),
    _Line('system package', 'pacote do sistema'),
    _Line('plan written to plan.md', 'plano escrito em plan.md'),
    _Line(
      'Added a token bucket per API key and its tests: 31 pass. The diff touches 4 files in middleware/ and is ready to '
          'review.',
      'Adicionou um token bucket por chave de API e os testes: 31 passam. O diff mexe em 4 arquivos em middleware/ e '
          'está pronto para revisão.',
    ),
    _Line(
      'Found the failing test: the expiry check uses < where it needs <=. It fixes that next.',
      'Achou o teste que falha: a checagem de expiração usa < onde precisa de <=. Corrige isso em seguida.',
    ),
    _Line(
      'Wants to run {1} to clear the old build before rebuilding. Waiting for you to allow it or say another way.',
      'Quer rodar {1} para limpar o build antigo antes de reconstruir. Esperando você permitir ou sugerir outro jeito.',
    ),
    _Line(
      'Wants to run {1} to build the Postgres driver. Waiting for you to allow it or say another way.',
      'Quer rodar {1} para compilar o driver do Postgres. Esperando você permitir ou sugerir outro jeito.',
    ),
    _Line('Started the dev server on :5173.', 'Subiu o servidor de dev em :5173.'),
    // What the demo box says as it goes (FakeBox's writes and asked summaries).
    _Line('pytest -q · {1} of {2}', 'pytest -q · {1} de {2}'),
    _Line('{1} of {2} passed', '{1} de {2} passaram'),
    _Line(
      'Ran the retry tests: all {1} pass after the expiry fix. The diff is ready for review.',
      'Rodou os testes de retry: os {1} passam depois da correção da expiração. O diff está pronto para revisão.',
    ),
    _Line(
      'Waits on its own dialog: {1}. It needs your answer.',
      'Espera no próprio diálogo: {1}. Precisa da sua resposta.',
    ),
    _Line('Stopped on an error: {1}.', 'Parou num erro: {1}.'),
    _Line('Finished: {1}. Worth a look.', 'Terminou: {1}. Vale uma olhada.'),
    _Line('Working: {1}. Nothing for you yet.', 'Trabalhando: {1}. Nada para você ainda.'),
    _Line('Idle in {1}. Nothing for you.', 'Parada em {1}. Nada para você.'),
    _Line('a question', 'uma pergunta'),
    _Line('see the screen', 'veja a tela'),
    _Line('nothing left to do', 'nada mais a fazer'),
    _Line('busy', 'ocupada'),
    _Line('answered: {1}', 'respondido: {1}'),
    _Line('interrupted', 'interrompida'),
    _Line('stopped', 'parado'),
    _Line('new conversation', 'nova conversa'),
    _Line('Allow run', 'Permitir rodar'),
    _Line('{1} file(s) conflict with {2}', '{1} arquivo(s) em conflito com {2}'),
    _Line('committed and merged into {1}', 'commit e merge em {1} feitos'),
    _Line('resolving conflict with {1}…', 'resolvendo conflito com {1}…'),
    _Line('committing changes on {1}…', 'fazendo commit das mudanças em {1}…'),
    _Line('fixing failed push on {1}…', 'corrigindo o push que falhou em {1}…'),
    _Line('sync ({1}) conflict with {2} in: {3}', 'sync ({1}) em conflito com {2} em: {3}'),
    _Line('conflicts with {1} in {2}', 'conflitos com {1} em {2}'),
  ];
}

/// One line in both languages, with `{1}`, `{2}`… where its words vary (said again in the other language too).
class _Line {
  _Line(this.enText, this.ptText) : en = _pattern(enText), pt = _pattern(ptText);

  final String enText;
  final String ptText;
  final RegExp en;
  final RegExp pt;

  /// [template] as a whole-line pattern, each `{n}` a group (in order).
  static RegExp _pattern(String template) =>
      RegExp('^${template.split(RegExp(r'\{\d\}')).map(RegExp.escape).join('(.+?)')}\$');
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
  /// The box's own words (the sysop's, the agent's, the goal) follow [language]: `pt` for Brazilian Portuguese, else
  /// English; it is read as each line is said, so a change of the app's language is heard from the next one (M83).
  DemoStory(this.box, {String Function()? language}) : _language = language ?? _english {
    _sub = box.events.listen(_heard);
  }

  static String _english() => 'en';

  final String Function() _language;

  /// [en], or [pt] when the story speaks Portuguese.
  String _t(String en, String pt) => _language() == 'pt' ? pt : en;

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

  /// The goal in Portuguese.
  static const goalTextPt = 'Adicionar jitter às novas tentativas de pagamento e deixar pronto para o merge';

  /// The agent's name, the same in the card, the dialog and the sysop's words.
  static const agentTitle = 'Retry Jitter';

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
    DemoStoryStage.goal || DemoStoryStage.working || DemoStoryStage.finishing => _t(
      '$agentTitle is adding jitter to the payment retries in a worktree. I will tell you when it is ready to merge.',
      '$agentTitle está adicionando jitter às novas tentativas de pagamento numa worktree. Aviso quando estiver '
          'pronta para o merge.',
    ),
    DemoStoryStage.approval => _t(
      '$agentTitle waits for you: it asks to run `$command`. Hold Allow to let it.',
      '$agentTitle espera por você: pede para rodar `$command`. Segure Permitir para deixar.',
    ),
    DemoStoryStage.merge => _t(
      'The branch $branch is ready: 2 commits, all $_tests tests pass. Merge it from home.',
      'A branch $branch está pronta: 2 commits, os $_tests testes passam. Faça o merge pela tela inicial.',
    ),
    DemoStoryStage.ended => _t('Done: $branch is merged into main.', 'Pronto: merge de $branch em main feito.'),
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
      final goal = box.sendGoal(_t(goalText, goalTextPt), source: GoalSource.appVoice);
      _goalId = goal.goalId;
      return [
        box.emit(
          EventData.goalStarted(GoalRef(goalId: goal.goalId)),
          subject: EventSubject(goalId: goal.goalId),
        ),
        box.setSysop(state: SysopState.working, sentence: _t('reading shop-api', 'lendo shop-api')),
        box.step(_step('1', 'read_tab', _readStep, StepState.running)),
      ];
    }
    final folder = box.snapshot.folders.first;
    final opened = box.openTab(
      Agent(
        agentId: agentId,
        index: 1,
        title: agentTitle,
        kind: AgentKind.claude,
        state: AgentState.working,
        progress: 0,
        message: _t('reading src/payments/retry.py', 'lendo src/payments/retry.py'),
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
      box.step(_step('1', 'read_tab', _readStep, StepState.ok)),
      opened,
      box.step(_step('2', 'run', _runStep, StepState.running, agent: agentId)),
      box.setSysop(state: SysopState.working, sentence: _t('$agentTitle is on it', '$agentTitle está cuidando disso')),
    ];
  }

  /// A working beat: the agent moves by [step], and at [until] does [then].
  List<BoxEvent> _work(int step, {required int until, required List<BoxEvent> Function() then}) {
    final progress = box.agent(agentId).progress ?? 0;
    if (progress + step >= until) return then();
    final next = progress + step;
    final testing = next > 70;
    final ran = (_tests * (next - 70) / 30).round();
    final message = testing
        ? _t('pytest -q · $ran of $_tests', 'pytest -q · $ran de $_tests')
        : _t('editing src/payments/retry.py', 'editando src/payments/retry.py');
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
      box.setStatus(
        agentId,
        AgentState.idle,
        message: _t(
          'needs libpq-dev to build the Postgres driver',
          'precisa de libpq-dev para compilar o driver do Postgres',
        ),
      ),
      box.setSummary(
        agentId,
        AgentSummary(
          text: _t(
            'Needs $command to build the Postgres driver its tests use. The sysop holds it for you to allow.',
            'Precisa de $command para compilar o driver do Postgres que os testes usam. O sysop segura o comando '
                'para você permitir.',
          ),
          attention: SummaryAttention.waiting,
          at: box.snapshot.serverTime,
          trigger: SummaryTrigger.turn,
          state: AgentState.idle,
          prompt: 1,
        ),
      ),
      box.step(_step('2', 'run', _runStep, StepState.ok, agent: agentId)),
      box.step(
        _step(
          '3',
          'run',
          _t('run $agentTitle · waiting for you', 'rodar $agentTitle · esperando você'),
          StepState.running,
          agent: agentId,
        ),
      ),
      box.hold(
        Approval(
          approvalId: _approvalId,
          goalId: _goalId!,
          agentId: agentId,
          mode: ApprovalMode.approval,
          risk: Risk.high,
          reasons: ['sudo', _t('system package', 'pacote do sistema')],
          action: 'run',
          text: command,
          state: ApprovalState.pending,
        ),
      ),
      // The place the dialog names too ("Allow in Retry Jitter?"): the agent, not its repository (M83).
      box.setSysop(
        state: SysopState.approval,
        sentence: _t('waiting for you: allow in $agentTitle?', 'esperando você: permitir em $agentTitle?'),
      ),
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
        box.say(
          _goalId!,
          _t(
            'Cancelled. The tests need the Postgres headers, so $agentTitle asks once more.',
            'Cancelado. Os testes precisam dos headers do Postgres, então $agentTitle pede mais uma vez.',
          ),
        ),
        box.setStatus(
          agentId,
          AgentState.working,
          progress: _askAt - _before,
          message: _t('looking for another way', 'procurando outro jeito'),
        ),
      ];
    }
    _to(DemoStoryStage.finishing);
    return _backToWork(
      [
        box.emit(
          EventData.goalStarted(GoalRef(goalId: _goalId!)),
          subject: EventSubject(goalId: _goalId),
        ),
        box.step(_step('3', 'run', '${_t('run', 'rodar')} $agentTitle · $command', StepState.ok, agent: agentId)),
        box.step(_step('4', 'run', '${_t('run', 'rodar')} $agentTitle · pytest -q', StepState.running, agent: agentId)),
        box.setSummary(agentId, null),
        box.setStatus(
          agentId,
          AgentState.working,
          progress: _askAt,
          message: _t('installing libpq-dev', 'instalando libpq-dev'),
        ),
        box.setSysop(
          state: SysopState.working,
          sentence: _t('$agentTitle runs the tests', '$agentTitle roda os testes'),
        ),
      ],
      _t('installing libpq-dev', 'instalando libpq-dev'),
      _askAt,
    );
  }

  /// Back at work after the approval: its pulse at once, so the card's line says what it does from the first beat.
  List<BoxEvent> _backToWork(List<BoxEvent> events, String message, int progress) {
    box.pulse(agentId, PulseKind.edit, message, progress: progress);
    return events;
  }

  /// The tests pass: the agent is done, its worktree waits to be merged, and the sysop says so.
  List<BoxEvent> _finish() {
    final done = box.setStatus(
      agentId,
      AgentState.done,
      message: _t('$_tests of $_tests passed', '$_tests de $_tests passaram'),
    );
    final events = [
      done,
      box.setSummary(
        agentId,
        AgentSummary(
          text: _t(
            'Added full jitter to the payment retries and capped the backoff at 30 s: all $_tests tests pass. '
                'The branch is ready to merge.',
            'Adicionou full jitter às novas tentativas de pagamento e limitou o backoff a 30 s: os $_tests testes '
                'passam. A branch está pronta para o merge.',
          ),
          attention: SummaryAttention.review,
          at: done.ts,
          trigger: SummaryTrigger.done,
          state: AgentState.done,
          prompt: 1,
        ),
      ),
      box.step(
        _step(
          '4',
          'run',
          _t('run $agentTitle · $_tests passed', 'rodar $agentTitle · $_tests passaram'),
          StepState.ok,
          agent: agentId,
        ),
      ),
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
        reply: _t(
          'Done: the payment retries now use full jitter, capped at 30 s. All $_tests tests pass in `$branch`, '
              '2 commits ahead of main. Merge it when you are ready.',
          'Pronto: as novas tentativas de pagamento agora usam full jitter, limitado a 30 s. Os $_tests testes '
              'passam em `$branch`, 2 commits à frente de main. Faça o merge quando quiser.',
        ),
      ),
      box.setSysop(
        state: SysopState.idle,
        sentence: _t('$branch is ready to merge', '$branch está pronta para o merge'),
      ),
    ];
    _to(DemoStoryStage.merge);
    return events;
  }

  /// Paused until the worktree is merged; then the story ends.
  List<BoxEvent> _afterMerge() {
    if (box.snapshot.worktrees.any((w) => w.worktreeId == worktreeId)) return const [];
    _to(DemoStoryStage.ended);
    return [
      box.setSysop(state: SysopState.idle, sentence: _t('merged $branch into main', 'merge de $branch em main feito')),
    ];
  }

  String get _readStep => _t('read shop-api · src/payments/retry.py', 'ler shop-api · src/payments/retry.py');

  String get _runStep => _t(
    'run $agentTitle · add full jitter to the retries',
    'rodar $agentTitle · adicionar full jitter às novas tentativas',
  );

  void close() {
    unawaited(_sub.cancel());
    unawaited(_stages.close());
  }
}
