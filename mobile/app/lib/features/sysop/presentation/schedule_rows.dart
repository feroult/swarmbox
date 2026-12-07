part of 'conversation.dart';

// A schedule's runs between two of your messages, as the Studio's sysop draws them since its gold work: one row per
// schedule ("Pulse · runs 1–5 · pulse ok · last 03:06"), what a run told you as a bell line under it, a run that failed
// for a reason of the box as a dim line of it, quiet schedules sharing one line, and the run that goes as the row's
// state with Stop beside it. A run that failed on its own, was stopped, asks you or waits for your approval keeps a turn
// of its own and ends its row. A row opens a sheet of its runs as ranges; a run opens its own sheet.

/// How many news lines a row shows; the earlier ones are in its sheet.
const _newsShown = 3;

/// A schedule's row: its runs that stayed in it, oldest first.
final class _Row {
  _Row(this.key, this.first);

  /// Its automation and first run: kept while it lasts.
  final String key;
  final Turn first;
  final List<Turn> runs = [];

  Turn? get live => runs.where((r) => r.live).lastOrNull;
  List<Turn> get ended => [
    for (final r in runs)
      if (!r.live) r,
  ];
  List<Turn> get news => [
    for (final r in runs)
      if (r.news != null) r,
  ];
  List<Turn> get failed => [
    for (final r in runs)
      if (r.phase == GoalPhase.failed) r,
  ];

  /// What its runs said: nothing (all quiet), one thing (each said the same), or several changes.
  List<String> get saidKeys => [
    ...{for (final r in _said(ended)) _replyKey(r.reply!)},
  ];

  /// The same row with its runs as the conversation has them now (a run that ended, one that left the window), for a
  /// sheet that stays open while they change.
  _Row now(Map<String, Turn> byId) {
    final runs = [for (final r in this.runs) ?byId[r.goalId]];
    return _Row(key, runs.firstOrNull ?? first)..runs.addAll(runs.isEmpty ? this.runs : runs);
  }

  /// Nothing to say beyond its words: no news, nothing running, no failure, one thing said at most. Such rows of one
  /// stretch share one line.
  bool get plain => news.isEmpty && live == null && failed.isEmpty && saidKeys.length <= 1;
}

/// A timer run whose words count as the row's: it ended done with a reply, not quiet, and told you nothing.
Iterable<Turn> _said(List<Turn> runs) =>
    runs.where((r) => r.phase == GoalPhase.done && !r.quiet && r.news == null && (r.reply?.trim().isNotEmpty ?? false));

/// A run's reply without times, counts, case, marks and end punctuation (the box's runReplyKey): two runs with the same
/// key said the same.
String _replyKey(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[`*_]'), '')
    .replaceAll(RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?'), '#t')
    .replaceAll(RegExp(r'\d+(?:[.,]\d+)?'), '#')
    .replaceAll(RegExp(r'[\s.!…]+$'), '')
    .trim();

/// The first line of a reply, without Markdown's marks.
String _firstLine(String text) =>
    text.trim().split('\n').first.replaceAll(RegExp(r'[`*]'), '').replaceFirst(RegExp(r'^[#>\s]+'), '').trim();

/// A timer run stays in its schedule's row unless it failed on its own, was stopped, or waits for you.
bool _ownTurn(Turn run) =>
    run.phase == GoalPhase.stopped ||
    run.phase == GoalPhase.waiting ||
    run.held != null ||
    run.question != null ||
    (run.phase == GoalPhase.failed && !(run.failure ?? GoalFailure.other).ofTheBox);

/// A run's one time: when it ended, or when it started while it goes.
DateTime _runTime(Turn run) => run.endedAt ?? run.createdAt;

/// The runs' numbers as one range: "run 4", "runs 1–5", "runs 2–3, 5"; "6 runs" when the box did not number them.
String _runRange(AppLocalizations l10n, List<Turn> runs) {
  final nums = [
    for (final r in runs)
      if (r.automationRun != null) r.automationRun!,
  ]..sort();
  if (nums.isEmpty || nums.length != runs.length) return l10n.runsCount(runs.length);
  if (nums.length == 1) return l10n.timerRunNumber(nums.single);
  final parts = <String>[];
  var (a, b) = (nums.first, nums.first);
  for (final n in nums.skip(1)) {
    if (n == b + 1) {
      b = n;
      continue;
    }
    parts.add(a == b ? '$a' : '$a–$b');
    (a, b) = (n, n);
  }
  parts.add(a == b ? '$a' : '$a–$b');
  return l10n.runsNumbers(parts.join(', '));
}

/// A failure in its short form, for a run's line: "out of quota until 14:00".
String _failShort(BuildContext context, Turn t) {
  final l10n = context.l10n;
  final failure = t.failure ?? GoalFailure.other;
  if (failure == GoalFailure.brainQuota && t.failureUntil != null && t.backAt == null) {
    return l10n.goalFailedQuotaUntil(_hm(context, t.failureUntil!));
  }
  return l10n.goalFailedShort(failure.name);
}

/// What the row's runs said, in a few words: "nothing new", the one thing each said ("pulse ok"), or "3 changes".
String _rowWords(BuildContext context, _Row row) {
  final l10n = context.l10n;
  final keys = row.saidKeys;
  if (keys.isEmpty) return l10n.timerRunNothingNew;
  if (keys.length == 1) return _firstLine(_said(row.ended).last.reply!);
  return l10n.rowChanges(keys.length);
}

/// The row's line: name · range · words · last time; the run that goes adds its state.
String _rowText(BuildContext context, _Row row, {bool named = true}) {
  final l10n = context.l10n;
  final ended = row.ended;
  final live = row.live;
  return [
    if (named) _runName(context, row.first),
    if (ended.isNotEmpty) ...[
      _runRange(l10n, ended),
      _rowWords(context, row),
      if (live == null)
        ended.length == 1 ? _hm(context, _runTime(ended.last)) : l10n.quietRunsLast(_hm(context, _runTime(ended.last))),
      if (live == null && ended.last.late) l10n.timerRunLate,
    ],
    if (live != null) ...[
      if (live.automationRun != null) l10n.timerRunNumber(live.automationRun!),
      live.phase == GoalPhase.running ? l10n.runWorking : l10n.runQueued,
    ],
  ].join(' · ');
}

/// The rows' runs, quiet schedules' rows folded into one shared line, in the conversation (built oldest first).
final class _Rows {
  /// Makes the items of the conversation, oldest first: your turns, the rows (where their first run fell), the runs with
  /// a turn of their own, the notes.
  static List<(DateTime, Object)> build(List<(DateTime, Object)> oldestFirst) {
    final out = <(DateTime, Object)>[];
    final open = <String, _Row>{};
    var stretch = <_Row>[];
    void close() {
      // Quiet schedules of one stretch share one line, where the first of them was.
      final plain = [
        for (final r in stretch)
          if (r.plain) r,
      ];
      // Two schedules at least: a schedule split by a run of its own keeps its two rows.
      if ({for (final r in plain) r.first.automationId ?? r.first.origin.name}.length > 1) {
        final at = out.indexWhere((e) => identical(e.$2, plain.first));
        out[at] = (out[at].$1, _Shared(plain));
        out.removeWhere((e) => e.$2 is _Row && plain.contains(e.$2));
      }
      open.clear();
      stretch = [];
    }

    for (final (at, entry) in oldestFirst) {
      switch (entry) {
        case final Turn t when !t.isTimerRun:
          close();
          out.add((at, t));
        case final Turn run when _ownTurn(run):
          open.remove(run.automationId ?? run.origin.name); // the next runs start a new row under it
          out.add((at, run));
        case final Turn run:
          final key = run.automationId ?? run.origin.name;
          final row = open.putIfAbsent(key, () {
            final r = _Row('$key-${run.goalId}', run);
            stretch.add(r);
            out.add((at, r));
            return r;
          });
          row.runs.add(run);
        default:
          out.add((at, entry));
      }
    }
    close();
    return out;
  }
}

/// Quiet schedules of one stretch, sharing one line.
final class _Shared {
  _Shared(this.rows);

  final List<_Row> rows;
}

/// A schedule's row in the conversation: its line (a tap opens its runs), the run that goes with Stop beside it, the
/// line a failure of the box leaves, and what its runs told you.
class _ScheduleRowView extends StatelessWidget {
  const _ScheduleRowView({super.key, required this.row});

  final _Row row;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final text = _rowText(context, row);
    final live = row.live;
    final failed = row.failed;
    final news = row.news;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          identifier: 'sysop-chat.schedule-row',
          container: true,
          button: true,
          label: text,
          onTapHint: l10n.quietRunsShow,
          excludeSemantics: true,
          child: InkWell(
            key: Key('schedule-row-${row.key}'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _openRow(context, row),
            child: _DimRow(
              glyph: _runGlyph(row.first),
              text: text,
              trailing: live?.phase == GoalPhase.running
                  ? _StopRunButton(key: Key('row-stop-${row.key}'))
                  : SbIcon('chev-right', size: 12, color: c.textDim),
            ),
          ),
        ),
        if (failed.isNotEmpty) _FailedRunsLine(runs: failed),
        if (news.length > _newsShown)
          Padding(
            padding: const EdgeInsets.only(left: 26),
            child: InkWell(
              key: Key('row-earlier-${row.key}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => _openRow(context, row),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.rowEarlierNews(news.length - _newsShown),
                    style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textDim),
                  ),
                ),
              ),
            ),
          ),
        for (final r in news.skip((news.length - _newsShown).clamp(0, news.length))) _NewsLine(run: r),
      ],
    );
  }
}

/// What a run told you (its notify), under its row: a bell, the sentence whole up to three lines, its time last. A tap
/// opens the run.
class _NewsLine extends StatelessWidget {
  const _NewsLine({required this.run});

  final Turn run;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final text = '${run.news} · ${_hm(context, _runTime(run))}';
    return Semantics(
      identifier: 'sysop-chat.run-news',
      container: true,
      button: true,
      label: text,
      onTapHint: l10n.timerRunOpen,
      excludeSemantics: true,
      child: InkWell(
        key: Key('news-${run.goalId}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => _openRun(context, run),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 6, 0, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: SbIcon('bell', size: 12, color: c.accent),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The runs of a row that failed for a reason of the box, as one dim line: "run 5 · failed: out of quota until 14:00",
/// its cause said once; "quota back 15:02" when it passed.
class _FailedRunsLine extends StatelessWidget {
  const _FailedRunsLine({required this.runs});

  final List<Turn> runs;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final last = runs.last;
    final text = [
      _runRange(l10n, runs),
      l10n.rowFailedLine(_failShort(context, last)),
      if (last.backAt != null)
        l10n.goalFailedBack((last.failure ?? GoalFailure.other).name, _hm(context, last.backAt!)),
    ].join(' · ');
    return Semantics(
      container: true,
      button: true,
      label: text,
      onTapHint: l10n.timerRunOpen,
      excludeSemantics: true,
      child: InkWell(
        key: Key('row-failed-${last.goalId}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => _openRun(context, last),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 4, 0, 4),
          child: Row(
            children: [
              // A ring, not the error dot: the run's own work did not fail.
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: last.backAt == null ? c.warning : c.textDim, width: 1.5),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textDim),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Stop beside a running row: ends that run only, the schedule goes on.
class _StopRunButton extends ConsumerWidget {
  const _StopRunButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Semantics(
      button: true,
      label: l10n.rowStopRun,
      excludeSemantics: true,
      // A quiet word in the error colour, not a red block: it ends one run, the schedule goes on.
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _stopRun(context, ref),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text(
                l10n.stop,
                style: SbTheme.sans(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: c.danger),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stops the run that goes (the sysop's stop ends only the running goal: its schedule keeps its next runs).
Future<void> _stopRun(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final words = context.failureWords;
  final messenger = ScaffoldMessenger.maybeOf(context);
  void say(String text) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  unawaited(HapticFeedback.mediumImpact());
  try {
    await ref.read(sysopCommandsProvider).stop();
    say(l10n.rowStopped);
  } on CommandFailure catch (f) {
    say(words(f.kind));
  }
}

/// Quiet schedules of one stretch, on one line: "Watch: nothing new · Pulse: pulse ok · last 07:16"; four or more are
/// counted. A tap opens each schedule's row in a sheet.
class _SharedRunsView extends StatelessWidget {
  const _SharedRunsView({super.key, required this.shared});

  final _Shared shared;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final rows = shared.rows;
    final last = rows.map((r) => _runTime(r.ended.last)).reduce((a, b) => a.isAfter(b) ? a : b);
    final runs = rows.fold<int>(0, (n, r) => n + r.runs.length);
    final text = [
      if (rows.length > 3)
        '${l10n.sharedSchedules(rows.length)} · ${l10n.runsCount(runs)} · ${l10n.timerRunNothingNew}'
      else
        for (final r in rows) '${_runName(context, r.first)}: ${_rowWords(context, r)}',
      l10n.quietRunsLast(_hm(context, last)),
    ].join(' · ');
    return Semantics(
      identifier: 'sysop-chat.shared-runs',
      container: true,
      button: true,
      label: text,
      onTapHint: l10n.quietRunsShow,
      excludeSemantics: true,
      child: InkWell(
        key: const Key('shared-runs'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => showSbSheet<void>(context, builder: (sheet, _) => _SharedSheet(shared: shared)),
        child: _DimRow(
          glyph: 'clock-sm',
          text: text,
          trailing: SbIcon('chev-right', size: 12, color: c.textDim),
        ),
      ),
    );
  }
}

/// The schedules a shared line holds, each as its row; a tap opens that row's runs.
class _SharedSheet extends ConsumerWidget {
  const _SharedSheet({required this.shared});

  final _Shared shared;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final byId = _turnsById(ref);
    return SingleChildScrollView(
      key: const Key('shared-sheet'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.sharedSheetTitle,
              style: SbTheme.sans(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, color: c.text),
            ),
          ),
          const SizedBox(height: 12),
          for (final r in [for (final r in shared.rows) r.now(byId)])
            InkWell(
              key: Key('shared-row-${r.key}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => _openRow(context, r),
              child: _DimRow(
                glyph: _runGlyph(r.first),
                text: _rowText(context, r),
                trailing: SbIcon('chev-right', size: 12, color: c.textDim),
              ),
            ),
        ],
      ),
    );
  }
}

/// The conversation's turns by goal id, as they are now: a sheet reads its runs again from them.
Map<String, Turn> _turnsById(WidgetRef ref) => {
  for (final t in ref.watch(sysopHomeProvider)?.turns ?? const <Turn>[]) t.goalId: t,
};

void _openRow(BuildContext context, _Row row) {
  unawaited(HapticFeedback.selectionClick());
  showSbSheet<void>(context, builder: (sheet, _) => _RowSheet(row: row));
}

/// One line of a row's sheet: runs that said the same (or nothing), or one run alone.
final class _Range {
  _Range(this.runs);

  final List<Turn> runs;
}

/// The row's runs as ranges, oldest first: quiet runs in a row fold, so do runs that repeat a reply; a run with news,
/// a failed step or a failure stands alone.
List<_Range> _ranges(List<Turn> runs) {
  final out = <_Range>[];
  String? keyOf(Turn r) {
    if (r.live || r.news != null || r.hadFailedStep || r.phase != GoalPhase.done) return null;
    if (r.quiet) return '\u0000quiet';
    return r.reply == null ? null : _replyKey(r.reply!);
  }

  String? last;
  for (final r in runs) {
    final key = keyOf(r);
    if (key != null && key == last) {
      out.last.runs.add(r);
    } else {
      out.add(_Range([r]));
    }
    last = key;
  }
  return out;
}

/// A schedule's runs since your last message, in a sheet: its name, how many and when, Stop this run while one goes, and
/// its runs as ranges, each opening its last run.
class _RowSheet extends ConsumerWidget {
  const _RowSheet({required this.row});

  final _Row row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final row = this.row.now(_turnsById(ref));
    final runs = row.runs;
    final dim = SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim);
    final meta = [
      l10n.goalOrigin(row.first.origin.name),
      l10n.runsCount(runs.length),
      l10n.quietRunsLast(_hm(context, _runTime(runs.last))),
    ].join(' · ');
    return SingleChildScrollView(
      key: const Key('row-sheet'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              _runName(context, row.first),
              style: SbTheme.sans(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, color: c.text),
            ),
          ),
          const SizedBox(height: 4),
          Text(meta, style: dim),
          if (row.live?.phase == GoalPhase.running) ...[
            const SizedBox(height: 16),
            Material(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('row-sheet-stop'),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(_stopRun(context, ref));
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        SbIcon('stop', size: 16, color: c.danger),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.rowStopRun,
                                style: SbTheme.sans(
                                  fontSize: 15,
                                  height: 20 / 15,
                                  fontWeight: FontWeight.w600,
                                  color: c.danger,
                                ),
                              ),
                              Text(
                                l10n.rowStopRunLine,
                                style: SbTheme.sans(fontSize: 12.5, height: 17 / 12.5, color: c.textDim),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          for (final range in _ranges(runs).reversed) _RangeLine(range: range),
        ],
      ),
    );
  }
}

/// One range of a row's sheet: "runs 1–5 · pulse ok · last 03:06", "run 6 · failed: out of quota · 03:07"; a tap
/// opens its last run.
class _RangeLine extends StatelessWidget {
  const _RangeLine({required this.range});

  final _Range range;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final runs = range.runs;
    final last = runs.last;
    final time = _hm(context, _runTime(last));
    final words = switch (last) {
      Turn(live: true, phase: GoalPhase.running) => l10n.runWorking,
      Turn(live: true) => l10n.runQueued,
      Turn(phase: GoalPhase.failed) => l10n.rowFailedLine(_failShort(context, last)),
      Turn(phase: GoalPhase.stopped) => l10n.goalFootStopped,
      Turn(:final news?) => news,
      Turn(quiet: true) => l10n.timerRunNothingNew,
      Turn(:final reply?) when reply.trim().isNotEmpty => _firstLine(reply),
      _ => l10n.timerRunNothingNew,
    };
    final text = [_runRange(l10n, runs), words, runs.length > 1 ? l10n.quietRunsLast(time) : time].join(' · ');
    return Semantics(
      container: true,
      button: true,
      label: text,
      onTapHint: l10n.timerRunOpen,
      excludeSemantics: true,
      child: InkWell(
        key: Key('row-range-${last.goalId}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => _openRun(context, last),
        child: _DimRow(
          glyph: last.news != null ? 'bell' : _runGlyph(last),
          text: text,
          trailing: SbIcon('chev-right', size: 12, color: c.textDim),
        ),
      ),
    );
  }
}
