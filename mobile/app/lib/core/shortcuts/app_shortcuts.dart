import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/agents/application/sessions_provider.dart';
import '../../features/sysop/application/sysop_home_provider.dart';
import '../../features/sysop/presentation/new_session_sheet.dart';
import '../../router/router.dart';
import '../../router/routes.dart';
import 'focus_ring.dart';
import 'shortcut_keys.dart';
import 'shortcuts_sheet.dart';

/// What ⌘K does: home's search registers it while it is on screen (null: there is no search to go to, and the list of
/// shortcuts leaves ⌘K out).
final searchShortcutProvider = NotifierProvider<SearchShortcut, VoidCallback?>(SearchShortcut.new);

class SearchShortcut extends Notifier<VoidCallback?> {
  @override
  VoidCallback? build() => null;

  // A notifier's setter is its API here: home's search sets and clears its own hook.
  // ignore: use_setters_to_change_properties
  void set(VoidCallback? focus) => state = focus;

  /// Clears the hook when it is still [focus] (a home that goes, while another may have set its own).
  void clear(VoidCallback focus) {
    if (ref.mounted && state == focus) state = null;
  }
}

/// Home's agents in the order home lists them (each repository's, then the shells): ⌘1 opens the first.
final shortcutAgentIdsProvider = Provider<List<String>>((ref) {
  final sessions = ref.watch(sessionsProvider);
  if (sessions == null) return const [];
  return [
    for (final g in sessions.groups)
      for (final r in g.rows) r.card.agentId,
    for (final s in sessions.shells) s.agentId,
  ];
});

/// The hardware keyboard's shortcuts over the whole app (in `MaterialApp.builder`, above the router's navigator).
///
/// A key reaches them only when the focused widget did not take it first: the terminal takes Esc, Tab, the Ctrl
/// chords and its own keys ([terminalKeysFor]), a text field its arrows and Return. The commands that open something
/// (⌘K, ⌘N, ⌘1–9, ⌘,) stand back while a sheet or a dialog is on top; Esc closes that sheet, as its swipe down does.
class AppShortcuts extends ConsumerWidget {
  const AppShortcuts({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    GoRouter router() => ref.read(routerProvider);
    BuildContext? navigatorContext() => router().routerDelegate.navigatorKey.currentContext;
    final ready = ref.watch(sysopHomeProvider) != null;

    return Shortcuts(
      shortcuts: appShortcutBindings(),
      child: Actions(
        actions: {
          SearchIntent: _Command<SearchIntent>(
            enabled: (_) => ref.read(searchShortcutProvider) != null,
            run: (_) {
              if (router().state.uri.path != Routes.sysop) router().go(Routes.sysop);
              ref.read(searchShortcutProvider)?.call();
            },
          ),
          NewSessionIntent: _Command<NewSessionIntent>(
            enabled: (_) => ready,
            run: (_) {
              final nav = navigatorContext();
              if (nav != null) showNewSessionSheet(nav);
            },
          ),
          OpenAgentIntent: _Command<OpenAgentIntent>(
            enabled: (i) => i.index < ref.read(shortcutAgentIdsProvider).length,
            run: (i) => router().go(Routes.lens(ref.read(shortcutAgentIdsProvider)[i.index])),
          ),
          SettingsIntent: _Command<SettingsIntent>(enabled: (_) => true, run: (_) => router().go(Routes.settings)),
          ShowShortcutsIntent: _Command<ShowShortcutsIntent>(
            enabled: (_) => true,
            run: (_) {
              final nav = navigatorContext();
              if (nav != null) showShortcutsSheet(nav);
            },
          ),
          BackIntent: CallbackAction<BackIntent>(onInvoke: (_) => _back(router())),
          MoveSelectionIntent: _FocusAction<MoveSelectionIntent>(_move),
          OpenSelectionIntent: _FocusAction<OpenSelectionIntent>(_open),
        },
        child: FocusRing(child: child),
      ),
    );
  }
}

/// A command that opens something: enabled when [enabled] says so and no sheet or dialog is on top.
class _Command<T extends Intent> extends Action<T> {
  _Command({required this.enabled, required this.run});

  final bool Function(T intent) enabled;
  final void Function(T intent) run;

  @override
  bool isEnabled(T intent) => !_popupOnTop() && enabled(intent);

  @override
  Object? invoke(T intent) {
    run(intent);
    return null;
  }
}

/// Selection keys (arrows, Return): enabled unless a text field has the focus (its own arrows and Return then); when
/// disabled, the key goes on to the text field's shortcuts.
class _FocusAction<T extends Intent> extends Action<T> {
  _FocusAction(this.run);

  final void Function(T intent) run;

  @override
  bool isEnabled(T intent) => !_editing();

  @override
  bool consumesKey(T intent) => !_editing();

  @override
  Object? invoke(T intent) {
    run(intent);
    return null;
  }
}

bool _popupOnTop() {
  final ctx = primaryFocus?.context;
  return ctx != null && ModalRoute.of(ctx) is PopupRoute;
}

bool _editing() {
  final focus = primaryFocus;
  final ctx = focus?.context;
  if (ctx == null) return false;
  return ctx.widget is EditableText || ctx.findAncestorStateOfType<EditableTextState>() != null;
}

/// Back: the sheet or dialog on top closes; else the page on top pops (the detail in two panes); home stays.
void _back(GoRouter router) {
  final ctx = primaryFocus?.context;
  final nav = ctx == null ? null : Navigator.maybeOf(ctx);
  if (nav != null && nav.canPop()) {
    nav.pop();
  } else if (router.canPop()) {
    router.pop();
  }
}

void _move(MoveSelectionIntent intent) {
  final focus = primaryFocus;
  if (focus == null) return;
  // Nothing in the screen has the focus yet (its scope has it): the first or last row takes it.
  if (focus is FocusScopeNode && focus.focusedChild == null) {
    final forward = intent.direction == TraversalDirection.down || intent.direction == TraversalDirection.right;
    forward ? focus.nextFocus() : focus.previousFocus();
    return;
  }
  focus.focusInDirection(intent.direction);
}

void _open(OpenSelectionIntent intent) {
  final ctx = primaryFocus?.context;
  if (ctx != null) Actions.maybeInvoke(ctx, const ActivateIntent());
}
