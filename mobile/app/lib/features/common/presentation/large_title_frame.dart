import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/layout/adaptive_scaffold.dart';
import '../../../core/platform/adaptive.dart';
import 'back_to_sysop.dart';
import 'screen_frame.dart';

/// A grouped list's screen with the platform's own collapsing title (Settings, the Box hub): on iOS a large title
/// under Back that folds into the bar as the list scrolls (`CupertinoSliverNavigationBar`), on Android a medium top
/// app bar whose title moves up into the bar (`SliverAppBar.medium`). [onRefresh] adds the platform's pull to refresh.
/// The content is capped and centred on wide windows (and in the tablet's detail pane) by [AdaptiveScaffold].
class LargeTitleFrame extends StatelessWidget {
  const LargeTitleFrame({super.key, required this.title, required this.children, this.listKey, this.onRefresh});

  final String title;

  /// The rows, in order, under the title.
  final List<Widget> children;

  /// The key of the scrolling list (tests find and drag it).
  final Key? listKey;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final cupertino = isCupertino(context);
    final pull = onRefresh;
    if (pull == null) return _frame(context, cupertino, null);
    // Pulled, the list ends with when it was read (M79); the slot plays the haptic.
    return RefreshSlot.custom(onRefresh: pull, builder: (context, refresh) => _frame(context, cupertino, refresh));
  }

  Widget _frame(BuildContext context, bool cupertino, Future<void> Function()? refresh) {
    final c = SbColors.of(context);
    final list = CustomScrollView(
      key: listKey,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (cupertino)
          CupertinoSliverNavigationBar(
            key: const Key('large-title'),
            leading: const BackToSysop(),
            automaticallyImplyLeading: false,
            automaticallyImplyTitle: false,
            transitionBetweenRoutes: false,
            backgroundColor: c.background,
            border: null,
            padding: const EdgeInsetsDirectional.only(start: 0, end: 8),
            largeTitle: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.sans(
                fontSize: 32,
                height: 38 / 32,
                fontWeight: FontWeight.w700,
                color: c.text,
              ).copyWith(letterSpacing: -0.6),
            ),
            middle: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
            ),
            alwaysShowMiddle: false,
          )
        else
          SliverAppBar.medium(
            key: const Key('large-title'),
            leading: const BackToSysop(),
            automaticallyImplyLeading: false,
            backgroundColor: c.background,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            foregroundColor: c.text,
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.sans(fontWeight: FontWeight.w600, color: c.text),
            ),
          ),
        if (refresh != null && cupertino) CupertinoSliverRefreshControl(onRefresh: refresh),
        SliverPadding(
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          sliver: SliverList.list(children: [...children, if (refresh != null) const RefreshStamp()]),
        ),
      ],
    );
    return AdaptiveScaffold(
      body: refresh != null && !cupertino ? RefreshIndicator(onRefresh: refresh, child: list) : list,
    );
  }
}
