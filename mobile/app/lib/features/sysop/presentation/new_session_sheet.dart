import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/sessions.dart';
import '../../common/presentation/screen_anchor.dart';
import '../../common/presentation/set_list.dart';
import '../../settings/domain/box_settings_info.dart';
import '../application/commands.dart';
import '../application/new_session.dart';
import 'command_words.dart';
import 'new_session/agent_list.dart';
import 'new_session/draft.dart';
import 'new_session/where_list.dart';

/// Opens New session: a sheet with detents (medium, then large) holding a native form. Agent › and Where › push their
/// lists inside the sheet (Where's repositories have their parts a level further, Another folder… browses the box's
/// folders to pick one, and New folder… names one the box makes when it starts, with a git init switch in the form);
/// the worktree switch says what it means under it; the first task's Done starts it, as the
/// primary button at the bottom does ("Start Claude in shop-api"). It opens with this device's last choice on this box,
/// else the box's defaults; [initialRepo] (a repository's +) or [initialKind] (`shell`) override them.
Future<void> showNewSessionSheet(BuildContext context, {String? initialRepo, String? initialKind}) => showSbSheet<void>(
  context,
  detents: const [0.62, 1.0],
  builder: (_, scroll) => ScreenAnchor(
    ScreenIds.newSessionSheet,
    child: _NewSessionSheet(scroll: scroll, initialRepo: initialRepo, initialKind: initialKind),
  ),
);

class _NewSessionSheet extends ConsumerStatefulWidget {
  const _NewSessionSheet({required this.scroll, this.initialRepo, this.initialKind});

  final ScrollController? scroll;
  final String? initialRepo;
  final String? initialKind;

  @override
  ConsumerState<_NewSessionSheet> createState() => _NewSessionSheetState();
}

class _NewSessionSheetState extends ConsumerState<_NewSessionSheet> {
  final _nav = GlobalKey<NavigatorState>();
  final _task = TextEditingController();
  late final NewSessionDraft _draft;

  /// Whether a page is pushed inside the sheet: then the system's back goes back in the sheet, not out of it.
  bool _nested = false;

  @override
  void initState() {
    super.initState();
    final defaults = ref.read(newSessionDefaultsProvider);
    final groups = ref.read(sessionsProvider)?.groups ?? const <SessionGroup>[];
    final repo = groups.where((g) => g.name == widget.initialRepo).firstOrNull;
    _draft =
        NewSessionDraft(
            kind: widget.initialKind ?? defaults.defaultKind,
            cwd: repo?.path ?? groups.firstOrNull?.path ?? '~',
            worktree: defaults.worktree,
          )
          ..kindChosen = widget.initialKind != null
          ..placeChosen = repo != null;
    _remembered(ref.read(newSessionMemoryProvider).value);
    _settleWorktree();
    _lastCwd = _draft.cwd;
    // Another place may change the switch's default (a repository whose agents all work in worktrees).
    _draft.addListener(_placeMoved);
    // The memory and the box's settings may come after the sheet opened: they fill what the person has not chosen.
    ref
      ..listenManual(newSessionMemoryProvider, (_, next) => _remembered(next.value))
      ..listenManual(newSessionDefaultsProvider, (_, d) => _defaults(d));
  }

  void _remembered(NewSessionMemory? m) {
    if (m == null) return;
    final defaults = ref.read(newSessionDefaultsProvider);
    _draft.update(() {
      final kind = m.kind;
      if (!_draft.kindChosen && kind != null && defaults.agents.any((a) => a.kind == kind)) _draft.kind = kind;
      if (!_draft.placeChosen && m.cwd != null) _draft.cwd = m.cwd!;
      if (!_draft.worktreeChosen) _draft.worktree = _worktreeDefault();
    });
  }

  void _defaults(NewSessionDefaults d) {
    final m = ref.read(newSessionMemoryProvider).value;
    _draft.update(() {
      if (!_draft.kindChosen && m?.kind == null) _draft.kind = d.defaultKind;
      if (!_draft.worktreeChosen) _draft.worktree = _worktreeDefault(d);
    });
  }

  /// The switch the person has not touched: as it was left, unless the box's setting changed since, else the box's
  /// default; on, with the box set to ask, while the repository's agents all work in worktrees, so the next one does
  /// not start in its main folder by accident (with one in the main folder, the box asks).
  bool _worktreeDefault([NewSessionDefaults? given]) {
    final NewSessionDefaults d = given ?? ref.read(newSessionDefaultsProvider);
    final left = _worktreeLeft(d);
    if (left || d.place != NewSessionPlace.ask) return left;
    final g = groupOf(_draft.cwd, ref.read(sessionsProvider)?.groups ?? const <SessionGroup>[]);
    return g != null && g.git && g.rows.isNotEmpty && g.rows.every((r) => r.inWorktree);
  }

  /// The switch as it was left, unless the box's setting changed since, else the box's default: what is remembered when
  /// the person did not touch it (not the repository's own reason for a worktree, which goes when its agents do).
  bool _worktreeLeft(NewSessionDefaults d) {
    final m = ref.read(newSessionMemoryProvider).value;
    return m?.worktree != null && m?.worktreeUnder == d.placeName ? m!.worktree! : d.worktree;
  }

  void _settleWorktree() {
    if (!_draft.worktreeChosen) _draft.worktree = _worktreeDefault();
  }

  String? _lastCwd;

  void _placeMoved() {
    if (_draft.cwd == _lastCwd) return;
    _lastCwd = _draft.cwd;
    final before = _draft.worktree;
    _settleWorktree();
    if (_draft.worktree != before) _draft.update(() {});
  }

  @override
  void dispose() {
    _draft.removeListener(_placeMoved);
    _task.dispose();
    _draft.dispose();
    super.dispose();
  }

  /// Starts what the form says; the box's refusal is said under the form, or, when one already works there, offered
  /// as a choice (open that one, or start this one in a new worktree).
  Future<void> _start() async {
    final d = _draft;
    if (d.submitting) return;
    final l10n = context.l10n;
    final groups = ref.read(sessionsProvider)?.groups ?? const <SessionGroup>[];
    final defaults = ref.read(newSessionDefaultsProvider);
    final group = groupOf(d.cwd, groups);
    final shell = d.kind == 'shell';
    // A new folder has no commits to branch from: no worktree, and the box makes it first.
    final asks = !shell && !d.newFolder && (group?.git ?? false);
    // Off: the same folder; with the box set to ask, the box decides (and asks when one already works there).
    final choice = !asks ? null : (d.worktree ? 'new' : (defaults.place == NewSessionPlace.ask ? null : 'same'));
    final kindName = newSessionKindName(l10n, d.kind);
    final place = placeName(d.cwd, groups);
    final messenger = ScaffoldMessenger.of(context);
    final sheet = Navigator.of(context);
    final haptics = ref.read(hapticsProvider);
    d.update(() {
      d.submitting = true;
      d.error = null;
    });
    try {
      await ref
          .read(newSessionStarterProvider)
          .start(
            kind: d.kind,
            cwd: d.cwd,
            worktreeChoice: choice,
            task: _task.text,
            worktree: !asks ? null : (d.worktreeChosen ? d.worktree : _worktreeLeft(defaults)),
            newFolderGitInit: d.newFolder ? d.gitInit : null,
          );
      haptics.medium();
      sheet.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(l10n.newSessionStarted(kindName, place)), duration: const Duration(seconds: 2)),
        );
    } on NewSessionRefusal catch (r) {
      if (!mounted) return;
      haptics.notify();
      d.update(() => d.submitting = false);
      if (r.collision) {
        await _collision(r);
      } else {
        // The new folder's refusals in the app's words (the box made nothing); else the box's own.
        final words = switch (r.code) {
          'folder_exists' => l10n.newSessionFolderExists(d.cwd),
          'folder_failed' => l10n.newSessionFolderFailed(d.cwd),
          'git_init_failed' => l10n.newSessionGitInitFailed,
          _ => r.kind == CommandFailureKind.refused && r.message != null ? r.message : context.failureWords(r.kind),
        };
        d.update(() => d.error = words);
      }
    } on CommandFailure catch (f) {
      // Started, and the first task did not go: the session is there; say why the task did not reach it.
      if (mounted) d.update(() => d.error = context.failureWords(f.kind));
    } finally {
      if (mounted && d.submitting) d.update(() => d.submitting = false);
    }
  }

  /// The box said an agent already works there: open that one, or start this one in a new worktree.
  Future<void> _collision(NewSessionRefusal r) async {
    final l10n = context.l10n;
    final router = GoRouter.of(context);
    final sheet = Navigator.of(context);
    final existing = r.existingId;
    final pick = await showActionSheet<String>(
      context,
      title: l10n.newSessionRefused,
      message: r.message,
      actions: [
        if (existing != null)
          SbAction(
            key: const Key('new-session-open-existing'),
            label: l10n.newSessionOpenExisting,
            value: 'open',
            icon: 'expand',
          ),
        SbAction(
          key: const Key('new-session-use-worktree'),
          label: l10n.newSessionUseWorktree,
          value: 'worktree',
          icon: 'branch',
        ),
      ],
    );
    if (!mounted) return;
    switch (pick) {
      case 'open' when existing != null:
        sheet.pop();
        unawaited(router.push(Routes.lens(existing)));
      case 'worktree':
        _draft.chooseWorktree(on: true);
        await _start();
      default:
        _draft.update(() => _draft.error = r.message ?? context.failureWords(r.kind));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_nested,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _nav.currentState?.maybePop();
      },
      child: Navigator(
        key: _nav,
        observers: [_NestObserver((nested) => setState(() => _nested = nested))],
        onGenerateInitialRoutes: (_, _) => [
          newSessionRoute<void>(
            context,
            (_) => _NewSessionForm(
              draft: _draft,
              task: _task,
              scroll: widget.scroll,
              onStart: _start,
              onClose: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tells whether a page is pushed above the form.
class _NestObserver extends NavigatorObserver {
  _NestObserver(this.onChange);

  final ValueChanged<bool> onChange;

  void _tell() {
    final nav = navigator;
    if (nav != null) WidgetsBinding.instance.addPostFrameCallback((_) => onChange(nav.canPop()));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _tell();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _tell();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _tell();
}

/// The form: Agent ›, Where ›, the worktree switch with its footer, the first task, and the primary button at the
/// bottom, above the keyboard.
class _NewSessionForm extends ConsumerWidget {
  const _NewSessionForm({
    required this.draft,
    required this.task,
    required this.scroll,
    required this.onStart,
    required this.onClose,
  });

  final NewSessionDraft draft;
  final TextEditingController task;
  final ScrollController? scroll;
  final Future<void> Function() onStart;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final groups = ref.watch(sessionsProvider)?.groups ?? const <SessionGroup>[];
    final defaults = ref.watch(newSessionDefaultsProvider);
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final shell = draft.kind == 'shell';
        final agent = defaults.agents.where((a) => a.kind == draft.kind).firstOrNull;
        final kindName = newSessionKindName(l10n, draft.kind, boxName: agent?.boxName);
        final place = placeName(draft.cwd, groups);
        final git = groupOf(draft.cwd, groups)?.git ?? false;
        final showWorktree = !shell && git && !draft.newFolder;
        final foot = draft.worktree
            ? l10n.newSessionWorktreeFootOn
            : defaults.place == NewSessionPlace.ask
            ? l10n.newSessionWorktreeFootAsk
            : l10n.newSessionWorktreeFootOff;
        return Column(
          key: const Key('new-session-sheet'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NewSessionBar(title: shell ? l10n.newShellTitle : l10n.newSessionTitle, onClose: onClose),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.only(top: 4, bottom: 16),
                children: [
                  SetGroup(
                    children: [
                      SetRow(
                        key: const Key('new-session-agent'),
                        leading: SbSprite(draft.kind, size: 16),
                        label: l10n.newSessionAgent,
                        value: kindName,
                        onTap: () =>
                            Navigator.of(context)
                                .push(newSessionRoute<void>(context, (_) => NewSessionAgentList(draft: draft))),
                      ),
                      SetRow(
                        key: const Key('new-session-where'),
                        leading: Icon(
                          draft.newFolder ? Icons.create_new_folder_outlined : Icons.folder_outlined,
                          size: 22,
                          color: draft.newFolder ? c.accent : c.textMuted,
                        ),
                        label: l10n.newSessionWhere,
                        value: draft.newFolder ? l10n.newSessionNewPlace(place) : place,
                        onTap: () =>
                            Navigator.of(context)
                                .push(newSessionRoute<void>(context, (_) => NewSessionWhereList(draft: draft))),
                      ),
                    ],
                  ),
                  if (showWorktree) ...[
                    const SizedBox(height: 20),
                    SetGroup(
                      children: [
                        MergeSemantics(
                          child: SetRow(
                            key: const Key('new-session-worktree'),
                            leading: SbIcon('branch', size: 20, color: c.textMuted),
                            label: l10n.newSessionWorktreeSwitch,
                            chevron: false,
                            trailing: adaptiveSwitch(
                              key: const Key('new-session-worktree-switch'),
                              value: draft.worktree,
                              onChanged: (on) {
                                ref.read(hapticsProvider).selection();
                                draft.chooseWorktree(on: on);
                              },
                            ),
                            onTap: () {
                              ref.read(hapticsProvider).selection();
                              draft.chooseWorktree(on: !draft.worktree);
                            },
                          ),
                        ),
                      ],
                    ),
                    SetFoot(foot),
                  ],
                  if (draft.newFolder) ...[
                    const SizedBox(height: 20),
                    SetGroup(
                      children: [
                        MergeSemantics(
                          child: SetRow(
                            key: const Key('new-session-git-init'),
                            leading: SbIcon('branch', size: 20, color: c.textMuted),
                            label: l10n.newSessionGitInit,
                            chevron: false,
                            trailing: adaptiveSwitch(
                              key: const Key('new-session-git-init-switch'),
                              value: draft.gitInit,
                              onChanged: (on) {
                                ref.read(hapticsProvider).selection();
                                draft.chooseGitInit(on: on);
                              },
                            ),
                            onTap: () {
                              ref.read(hapticsProvider).selection();
                              draft.chooseGitInit(on: !draft.gitInit);
                            },
                          ),
                        ),
                      ],
                    ),
                    SetFoot(
                      draft.gitInit
                          ? l10n.newSessionGitInitFootOn(draft.cwd)
                          : l10n.newSessionGitInitFootOff(draft.cwd),
                    ),
                  ],
                  if (!shell) ...[
                    SetHead(l10n.newSessionFirstTask),
                    SetGroup(
                      children: [
                        TextField(
                          key: const Key('new-session-task'),
                          controller: task,
                          minLines: 3,
                          maxLines: 6,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.done,
                          textCapitalization: TextCapitalization.sentences,
                          onSubmitted: (_) => unawaited(onStart()),
                          style: SbTheme.sans(fontSize: 15, height: 21 / 15, color: c.text),
                          decoration: InputDecoration(
                            hintText: l10n.newSessionFirstTaskHint,
                            hintStyle: SbTheme.sans(fontSize: 15, height: 21 / 15, color: c.textDim),
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            filled: false,
                            contentPadding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.separator)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (draft.error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              draft.error!,
                              key: const Key('new-session-error'),
                              style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.danger),
                            ),
                          ),
                        ),
                      FilledButton(
                        key: const Key('new-session-submit'),
                        onPressed: draft.submitting ? null : () => unawaited(onStart()),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          backgroundColor: c.accentStrong,
                          foregroundColor: c.onAccentStrong,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: draft.submitting
                            ? SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: c.onAccentStrong),
                              )
                            : Text(
                                switch ((shell, draft.newFolder)) {
                                  (true, true) => l10n.newSessionCreateAndOpenShell(place),
                                  (false, true) => l10n.newSessionCreateAndStart(place, kindName),
                                  (true, false) => l10n.newSessionOpenShellInPlace(place),
                                  (false, false) => l10n.newSessionStartInPlace(kindName, place),
                                },
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
