import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../router/routes.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/sysop_screen.dart';

/// The width from which the app shows list and detail side by side (Material's expanded window class, iPad's regular
/// width in landscape). Below it every screen is the phone's, pushed over home.
const double twoPaneMinWidth = 840;

/// The height it also needs: a phone on its side is wide but short (Material's compact height, iOS's compact vertical
/// size class), and keeps the phone's one screen at a time.
const double twoPaneMinHeight = Breakpoints.phoneLandscapeHeight;

/// The width of home's list on the left, in two panes.
const double twoPaneListWidth = 380;

/// List and detail on an expanded screen (§0.5, "list and detail on tablets"): home's list stays on the left and what
/// it opens (the Lens, the conversation, the viewer, a folder, the hub, Settings) is pushed on the right, in the
/// navigator of the shell route [child] is. Back pops the right side, down to an empty detail. Narrower, or before
/// the box has answered, [child] is the whole screen, exactly as on a phone.
///
/// Home moves between the two places under one [GlobalKey], so turning the tablet keeps its state (folded groups,
/// scroll), and the router's location is the selection, so it is kept too.
class TwoPane extends ConsumerStatefulWidget {
  const TwoPane({super.key, required this.location, required this.child});

  /// The router's current path: what the right side shows, and so what the list highlights.
  final String location;
  final Widget child;

  @override
  ConsumerState<TwoPane> createState() => _TwoPaneState();
}

class _TwoPaneState extends ConsumerState<TwoPane> {
  final _homeKey = GlobalKey(debugLabel: 'home');

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final split =
        size.width >= twoPaneMinWidth && size.height >= twoPaneMinHeight && ref.watch(sysopHomeProvider) != null;
    if (!split) {
      return _PaneScope(
        split: false,
        inDetail: false,
        location: widget.location,
        homeKey: _homeKey,
        child: widget.child,
      );
    }
    final c = SbColors.of(context);
    return _PaneScope(
      split: true,
      inDetail: false,
      location: widget.location,
      homeKey: _homeKey,
      child: ColoredBox(
        color: c.background,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: twoPaneListWidth,
              child: MediaQuery.removePadding(
                context: context,
                removeRight: true,
                child: SysopScreen(key: _homeKey),
              ),
            ),
            VerticalDivider(width: 1, thickness: 1, color: c.separator),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: true,
                child: _PaneScope(
                  split: true,
                  inDetail: true,
                  location: widget.location,
                  homeKey: _homeKey,
                  child: widget.child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaneScope extends InheritedWidget {
  const _PaneScope({
    required this.split,
    required this.inDetail,
    required this.location,
    required this.homeKey,
    required super.child,
  });

  final bool split;
  final bool inDetail;
  final String location;
  final GlobalKey homeKey;

  static _PaneScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PaneScope>();

  @override
  bool updateShouldNotify(_PaneScope old) =>
      split != old.split || inDetail != old.inDetail || location != old.location || homeKey != old.homeKey;
}

/// Home's route (`/`): home itself on a phone; in two panes, where home is on the left, the empty detail.
class PaneHome extends StatelessWidget {
  const PaneHome({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = _PaneScope.maybeOf(context);
    if (scope == null) return const SysopScreen();
    return scope.split ? const _EmptyDetail() : SysopScreen(key: scope.homeKey);
  }
}

/// Whether home's list shows beside the detail (an expanded screen, the box answering).
bool isTwoPane(BuildContext context) => _PaneScope.maybeOf(context)?.split ?? false;

/// Whether the detail on the right shows [path] or a screen under it (`/agents/t1` for `/agents/t1/terminal`): the
/// list highlights that row. Never on a phone, where the list is not on screen beside it.
bool paneShows(BuildContext context, String path) {
  final scope = _PaneScope.maybeOf(context);
  if (scope == null || !scope.split) return false;
  return scope.location == path || scope.location.startsWith('$path/');
}

/// Opens [location] from home's list: pushed over home on a phone; in two panes it replaces what the right side shows,
/// as a selection in a sidebar does, so Back from it returns to the empty detail, not to the previous pick. From the
/// detail itself (or a sheet), it is pushed on the right, with Back to where it was opened.
void openDetail(BuildContext context, String location) {
  final scope = _PaneScope.maybeOf(context);
  if (scope != null && scope.split && !scope.inDetail) {
    context.go(location);
  } else {
    context.push(location);
  }
}

/// The right side with nothing open: what to tap, and the sysop one tap away.
class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      key: const Key('two-pane-empty'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SbEmptyState(
              title: l10n.twoPaneEmptyTitle,
              body: l10n.twoPaneEmptyBody,
              sprites: const ['claude', 'sysop', 'codex'],
              actions: [
                FilledButton(
                  key: const Key('two-pane-empty-sysop'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => context.go(Routes.sysopChat),
                  child: Text(l10n.homeStateAskSysop),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
