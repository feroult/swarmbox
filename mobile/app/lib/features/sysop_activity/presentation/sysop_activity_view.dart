import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../admin/presentation/admin_load.dart';
import '../../agents/domain/agent_card.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../common/presentation/set_list.dart';
import '../../previews/presentation/swipe_row.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/sysop_activity_provider.dart';
import '../domain/sysop_activity.dart';

/// The conversation's Activity view (mobile plan M88; the Studio's Events tab): the sysop's automations, each swiping
/// to pause or resume (from the start edge) and to end (from the end edge, confirmed), with the same actions in a
/// sheet on a tap or a long press; its notes, swiping to delete (confirmed); and what it did by itself, filtered by
/// repository. Pull down to read the box again.
class SysopActivityView extends ConsumerStatefulWidget {
  const SysopActivityView({super.key});

  @override
  ConsumerState<SysopActivityView> createState() => _SysopActivityViewState();
}

class _SysopActivityViewState extends ConsumerState<SysopActivityView> {
  /// The repository the events are filtered to; null for all.
  String? _repo;

  Future<void> _refresh() {
    ref.read(hapticsProvider).medium();
    return ref.refresh(sysopActivityProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final agents = ref.watch(sysopHomeProvider)?.agents ?? const <AgentCard>[];
    return AdminLoad<SysopActivity>(
      key: const Key('sysop-activity'),
      value: ref.watch(sysopActivityProvider),
      onRefresh: _refresh,
      data: (a) {
        final repos = a.repos;
        final repo = repos.contains(_repo) ? _repo : null;
        final events = [
          for (final e in a.events)
            if (repo == null || e.repo == repo) e,
        ];
        return [
          SetHead(l10n.sysopActAutomationsHead, first: true),
          if (a.automations.isEmpty)
            SetFoot(l10n.sysopActAutomationsNone, first: true)
          else ...[
            SetGroup(children: [for (final x in a.automations) _AutomationRow(automation: x)]),
            if (a.automations.any((x) => x.actions.isNotEmpty)) SetFoot(l10n.sysopActAutomationsFoot),
          ],
          SetHead(l10n.sysopActNotesHead),
          if (a.notes.isEmpty)
            SetFoot(l10n.sysopActNotesNone, first: true)
          else ...[
            SetGroup(children: [for (final n in a.notes) _NoteRow(note: n)]),
            SetFoot(l10n.sysopActNotesFoot),
          ],
          SetHead(l10n.sysopActEventsHead),
          if (repos.isNotEmpty) _RepoFilter(repos: repos, selected: repo, onChanged: (r) => setState(() => _repo = r)),
          if (events.isEmpty)
            SetFoot(repo == null ? l10n.sysopActEventsNone : l10n.sysopActEventsNoneIn(repo), first: true)
          else
            SetGroup(
              children: [
                for (final e in events)
                  _EventRow(event: e, agent: agents.where((x) => x.agentId == e.agentId).firstOrNull),
              ],
            ),
        ];
      },
    );
  }
}

/// Runs [write], says how it went in a snack bar: [done] when the box took it, the failure's words otherwise.
Future<void> _run(
  BuildContext context,
  Future<void> Function() write,
  String done, {
  (String, Future<void> Function(), String)? undo,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final words = context;
  final failureWords = context.failureWords;
  String text;
  try {
    await write();
    text = done;
  } on CommandFailure catch (f) {
    if (!words.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(failureWords(f.kind)), duration: const Duration(seconds: 2)));
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        duration: Duration(seconds: undo == null ? 2 : 8),
        action: undo == null
            ? null
            : SnackBarAction(
                key: const Key('automation-undo'),
                label: undo.$1,
                onPressed: () => unawaited(_run(words, undo.$2, undo.$3)),
              ),
      ),
    );
}

// ---- automations ----

String _ago(AppLocalizations l10n, Duration d) {
  if (d.inMinutes < 1) return l10n.age('now', 0);
  if (d.inHours < 1) return l10n.age('m', d.inMinutes);
  if (d.inDays < 1) return l10n.age('h', d.inHours);
  return l10n.age('d', d.inDays);
}

/// "in 2h" for a time ahead: never "now" (a minute at least).
String _ahead(AppLocalizations l10n, Duration d) =>
    d.inHours < 1 ? l10n.age('m', d.inMinutes < 1 ? 1 : d.inMinutes) : _ago(l10n, d);

class _AutomationRow extends ConsumerWidget {
  const _AutomationRow({required this.automation});

  final Automation automation;

  String _line(AppLocalizations l10n) {
    final a = automation;
    final next = a.nextAt;
    final line = [
      l10n.sysopActKind(a.kind.name),
      switch (a.state) {
        AutomationState.active when next != null => l10n.sysopActNext(_ahead(l10n, next.difference(DateTime.now()))),
        AutomationState.active => null,
        AutomationState.paused => l10n.sysopActPausedBy(a.pausedBy?.name ?? 'other'),
        AutomationState.ended => a.why == null ? l10n.sysopActEnded : '${l10n.sysopActEnded}: ${a.why}',
      },
      if (a.state != AutomationState.ended)
        a.maxRuns != null && a.runs > 0 ? l10n.sysopActRunOf(a.runs, a.maxRuns!) : l10n.sysopActRuns(a.runs),
      if (a.failedRuns > 0) l10n.sysopActFailedRuns(a.failedRuns),
    ].nonNulls.join(' · ');
    // What it does comes first, in the box's words; the line of its state under it.
    return a.about == null ? line : '${a.about}\n$line';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final a = automation;
    final ended = a.state == AutomationState.ended;
    final actions = a.actions;
    final row = SetRow(
      key: Key('automation-${a.id}'),
      label: a.title,
      labelColor: ended ? c.textMuted : null,
      detail: _line(l10n),
      leading: Icon(
        a.kind == AutomationKind.trigger ? Icons.bolt_rounded : Icons.schedule_rounded,
        size: 20,
        color: switch (a.state) {
          AutomationState.active => c.accent,
          AutomationState.paused => c.warning,
          AutomationState.ended => c.textDim,
        },
      ),
      chevron: false,
      onTap: actions.isEmpty ? null : () => unawaited(_sheet(context, ref)),
      onLongPress: actions.isEmpty ? null : () => unawaited(_sheet(context, ref)),
    );
    if (actions.isEmpty) return row;
    final toggle = actions.first;
    return SwipeRow(
      background: c.surfaceRaised,
      fullSwipeLeading: true,
      fullSwipeTrailing: false,
      leading: [
        SwipeAction(
          key: Key('automation-${toggle.name}-${a.id}'),
          label: toggle == AutomationAction.pause ? l10n.sysopActPause : l10n.sysopActResume,
          icon: toggle == AutomationAction.pause ? Icons.pause_rounded : Icons.play_arrow_rounded,
          color: toggle == AutomationAction.pause ? c.warning : c.success,
          onTap: (ctx) => unawaited(act(ctx, ref, toggle)),
        ),
      ],
      trailing: [
        SwipeAction(
          key: Key('automation-cancel-${a.id}'),
          label: l10n.sysopActEnd,
          icon: Icons.stop_circle_rounded,
          color: c.danger,
          onTap: (ctx) => unawaited(act(ctx, ref, AutomationAction.cancel)),
        ),
      ],
      child: row,
    );
  }

  /// The automation's context sheet: what it does in plain words, its actions (End in red), and the sysop's own
  /// instructions behind Instructions (never the raw prompt up front).
  Future<void> _sheet(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final a = automation;
    final chosen = await showActionSheet<String>(
      context,
      title: a.title,
      message: a.about ?? (a.name == null ? null : a.description),
      actions: [
        for (final x in a.actions)
          SbAction(
            key: Key('automation-sheet-${x.name}'),
            label: switch (x) {
              AutomationAction.pause => l10n.sysopActPause,
              AutomationAction.resume => l10n.sysopActResume,
              AutomationAction.cancel || AutomationAction.restore => l10n.sysopActEnd,
            },
            value: x.name,
            destructive: x.destructive,
          ),
        if (a.prompt.isNotEmpty)
          SbAction(key: const Key('automation-sheet-instructions'), label: l10n.sysopActInstructions, value: _asked),
      ],
    );
    if (chosen == null || !context.mounted) return;
    if (chosen == _asked) return _instructions(context);
    await act(context, ref, AutomationAction.values.byName(chosen));
  }

  /// The sheet's choice that shows the instructions.
  static const _asked = 'instructions';

  /// The sysop's own prompt for each run, in a sheet of its own.
  Future<void> _instructions(BuildContext context) => showSbSheet<void>(
    context,
    builder: (sheet, _) {
      final c = SbColors.of(sheet);
      return SingleChildScrollView(
        key: const Key('automation-instructions'),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              sheet.l10n.sysopActInstructions,
              style: SbTheme.sans(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, color: c.text),
            ),
            const SizedBox(height: 12),
            SelectableText(
              automation.prompt,
              style: SbTheme.mono(fontSize: 12.5, height: 18 / 12.5, color: c.textMuted),
            ),
          ],
        ),
      );
    },
  );

  /// Does [action]: ending it asks first (a red, destructive confirm).
  Future<void> act(BuildContext context, WidgetRef ref, AutomationAction action) async {
    final l10n = context.l10n;
    if (action.destructive) {
      final sure = await showConfirm(
        context,
        title: l10n.sysopActEndTitle,
        body: l10n.sysopActEndBody(automation.description),
        confirmLabel: l10n.sysopActEnd,
        destructive: true,
        confirmKey: const Key('automation-cancel-confirm'),
        cancelKey: const Key('automation-cancel-keep'),
      );
      if (!sure || !context.mounted) return;
    }
    final commands = ref.read(sysopActivityCommandsProvider);
    await _run(
      context,
      () => commands.automation(automation.id, action),
      switch (action) {
        AutomationAction.pause => l10n.sysopActPausedDone,
        AutomationAction.resume => l10n.sysopActResumedDone,
        AutomationAction.cancel => l10n.sysopActEndedDone,
        AutomationAction.restore => l10n.sysopActRestored,
      },
      // An end can be undone for a while: Undo brings it back as it was, paused or active, with its runs.
      undo: action == AutomationAction.cancel
          ? (
              l10n.sysopActUndo,
              () => commands.automation(automation.id, AutomationAction.restore),
              l10n.sysopActRestored,
            )
          : null,
    );
  }
}

// ---- notes ----

class _NoteRow extends ConsumerWidget {
  const _NoteRow({required this.note});

  final SysopNote note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return SwipeRow(
      background: c.surfaceRaised,
      fullSwipeLeading: false,
      fullSwipeTrailing: true,
      trailing: [
        SwipeAction(
          key: Key('note-delete-${note.name}'),
          label: l10n.sysopActDelete,
          icon: Icons.delete_rounded,
          color: c.danger,
          onTap: (ctx) => unawaited(delete(ctx, ref)),
        ),
      ],
      child: SetRow(
        key: Key('note-${note.name}'),
        label: note.name,
        detail: note.preview,
        leading: Icon(Icons.sticky_note_2_rounded, size: 20, color: c.textMuted),
        trailing: _Age(note.updatedAt),
        chevron: false,
        onTap: () => unawaited(_sheet(context, ref)),
        onLongPress: () => unawaited(_sheet(context, ref)),
      ),
    );
  }

  /// The note's sheet: all of its preview, and Delete (red).
  Future<void> _sheet(BuildContext context, WidgetRef ref) async {
    final chosen = await showActionSheet<bool>(
      context,
      title: note.name,
      message: note.preview.isEmpty ? null : note.preview,
      actions: [
        SbAction(
          key: const Key('note-sheet-delete'),
          label: context.l10n.sysopActDelete,
          value: true,
          destructive: true,
        ),
      ],
    );
    if (chosen != true || !context.mounted) return;
    await delete(context, ref);
  }

  Future<void> delete(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final sure = await showConfirm(
      context,
      title: l10n.sysopActDeleteTitle(note.name),
      body: l10n.sysopActDeleteBody,
      confirmLabel: l10n.sysopActDelete,
      destructive: true,
      confirmKey: const Key('note-delete-confirm'),
      cancelKey: const Key('note-delete-keep'),
    );
    if (!sure || !context.mounted) return;
    await _run(
      context,
      () => ref.read(sysopActivityCommandsProvider).deleteNote(note.name),
      l10n.sysopActDeleted(note.name),
    );
  }
}

// ---- events ----

/// The repositories to filter the events by, as a row of chips that scrolls sideways: All first.
class _RepoFilter extends ConsumerWidget {
  const _RepoFilter({required this.repos, required this.selected, required this.onChanged});

  final List<String> repos;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = SbColors.of(context);
    Widget chip(String? repo, String label) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        key: Key('events-repo-${repo ?? 'all'}'),
        label: Text(
          label,
          style: SbTheme.sans(
            fontSize: 13.5,
            height: 18 / 13.5,
            fontWeight: selected == repo ? FontWeight.w600 : FontWeight.w500,
            color: selected == repo ? c.text : c.textMuted,
          ),
        ),
        selected: selected == repo,
        showCheckmark: false,
        backgroundColor: c.surfaceRaised,
        selectedColor: c.accentBg,
        side: BorderSide(color: selected == repo ? c.accent : c.separator),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        onSelected: (_) {
          if (selected == repo) return;
          ref.read(hapticsProvider).selection();
          onChanged(repo);
        },
      ),
    );
    return Semantics(
      container: true,
      label: l10n.sysopActFilterLabel,
      child: SingleChildScrollView(
        key: const Key('events-repo-filter'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
        child: Row(children: [chip(null, l10n.sysopActAllRepos), for (final r in repos) chip(r, r)]),
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, this.agent});

  final SysopEvent event;

  /// The agent it is about, when the box shows it now: a tap opens its Lens.
  final AgentCard? agent;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final e = event;
    final repo = e.repo ?? l10n.sysopActARepo;
    final (label, detail) = switch (e.kind) {
      SysopEventKind.autoname => (l10n.sysopActRenamed, e.text),
      SysopEventKind.autocontext => (
        l10n.sysopActContext(e.phase ?? 'made', repo),
        e.error ?? (e.took == null || e.phase == 'started' ? null : l10n.sysopActTook(e.took!.inSeconds)),
      ),
      SysopEventKind.notify => (
        e.text.isEmpty ? l10n.sysopActNotify(e.level?.name ?? 'ok') : e.text,
        e.text.isEmpty ? null : l10n.sysopActNotify(e.level?.name ?? 'ok'),
      ),
      SysopEventKind.automation => (l10n.sysopActAutomation(e.phase ?? 'fired'), e.text.isEmpty ? null : e.text),
      SysopEventKind.other => (e.text.isEmpty ? l10n.sysopActOther : e.text, null),
    };
    final (icon, color) = switch (e.kind) {
      _ when e.failed => (Icons.error_outline_rounded, c.danger),
      SysopEventKind.autoname => (Icons.drive_file_rename_outline_rounded, c.accent),
      SysopEventKind.autocontext => (Icons.menu_book_rounded, c.accent),
      SysopEventKind.notify => (
        Icons.notifications_rounded,
        switch (e.level) {
          SysopNotifyLevel.urgent => c.danger,
          SysopNotifyLevel.warn => c.warning,
          _ => c.success,
        },
      ),
      SysopEventKind.automation => (Icons.schedule_rounded, c.textMuted),
      SysopEventKind.other => (Icons.circle_outlined, c.textDim),
    };
    final a = agent;
    final row = SetRow(
      key: Key('event-${e.id}'),
      label: label,
      detail: [?detail, if (e.repo != null && e.kind != SysopEventKind.autocontext) e.repo!].join(' · ').nullIfEmpty,
      leading: Icon(icon, size: 20, color: color),
      trailing: _Age(e.at),
      onTap: a == null ? null : () => openLens(context, a),
    );
    return a == null ? row : Semantics(hint: l10n.sysopActOpenAgent, child: row);
  }
}

/// How long ago [at] was, short (5m, 2h), on a row's right: as narrow as its words.
class _Age extends StatelessWidget {
  const _Age(this.at);

  final DateTime at;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 12),
    child: Text(
      _ago(context.l10n, DateTime.now().difference(at)),
      style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: SbColors.of(context).textDim),
    ),
  );
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
