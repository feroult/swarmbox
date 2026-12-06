import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/application/link_actions.dart';
import '../../common/presentation/link_sheet.dart';
import '../../common/presentation/screen_frame.dart';
import '../../previews/presentation/swipe_row.dart';
import '../application/file_viewer.dart';
import '../application/folder_browser.dart';
import '../domain/file_doc.dart';
import '../domain/folder.dart';
import 'file_states.dart';

/// A folder of the box, pushed as its own page (a subfolder pushes another; Back and the edge swipe go up the way the
/// person came down), laid out as a Files app does it:
/// - the platform's collapsing title (iOS's large title, Android's medium top app bar) is the folder's name; a tap on
///   it, or a long press on Back, gives the folders above it to jump up to (iOS's title and Back menus);
/// - the order (Name, Date, Size), Show hidden files and List or Icons are the app bar's menu (iOS's pull-down, the
///   Android overflow), each choice with a checkmark;
/// - search filters the folder as the person types: on iOS a search field under the large title, out of sight until
///   the list is pulled down (as Files and Mail do); on Android the app bar's search button;
/// - a tap opens an entry (a folder pushes it, a file the viewer); a row swiped left gives Share and Copy path, swiped
///   right Tell the sysop; a long press gives all three in the action sheet. Pull down (again, on iOS) to read it again.
///
/// [agentId], when the browser was opened from an agent's Lens, is who the sysop hears about.
class FolderScreen extends ConsumerStatefulWidget {
  const FolderScreen({super.key, required this.path, this.agentId});

  final String path;
  final String? agentId;

  @override
  ConsumerState<FolderScreen> createState() => _FolderScreenState();
}

class _FolderScreenState extends ConsumerState<FolderScreen> {
  /// The iOS search field's strip under the large title: its 36 px field and the space around it.
  static const _searchHeight = 52.0;

  final _query = TextEditingController();
  ScrollController? _scroll;

  /// Android: the search field is open under the app bar.
  bool _searching = false;

  @override
  void dispose() {
    _query.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(folderProvider(widget.path));
    try {
      await ref.read(folderProvider(widget.path).future);
    } on Object {
      // The error is shown in place of the entries.
    }
  }

  void _closeSearch() {
    _query.clear();
    setState(() => _searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final cupertino = isCupertino(context);
    // On iOS the list opens scrolled past the search field, which a pull down then shows.
    final scroll = _scroll ??= ScrollController(initialScrollOffset: cupertino ? _searchHeight : 0);
    final folder = ref.watch(folderProvider(widget.path));
    final view = ref.watch(folderViewProvider);
    final views = ref.read(folderViewProvider.notifier);
    final shown = folder.value?.path ?? widget.path;
    final crumbs = folderCrumbs(shown);
    final name = _label(context, crumbs.isEmpty ? shown : crumbs.last.label);
    final items = folder.value == null
        ? null
        : arrangeFolder(folder.value!.items, sort: view.sort, showHidden: view.showHidden);
    final query = _query.text;
    final matches = items == null ? null : filterFolder(items, query);

    // The folders above this one, nearest first: the title's and Back's menu.
    final above = [
      for (final crumb in crumbs.reversed.skip(1))
        SbMenuItem(
          key: Key('folder-crumb-${crumb.path}'),
          label: _label(context, crumb.label),
          icon: 'folder-sm',
          onSelected: () => _goUpTo(context, crumb.path, agentId: widget.agentId),
        ),
    ];

    void choose(VoidCallback change) {
      unawaited(HapticFeedback.selectionClick());
      change();
    }

    final menu = AdaptiveMenuButton(
      label: l10n.folderViewOptions,
      buttonKey: const Key('folder-menu'),
      items: [
        for (final (sort, word) in [
          (FolderSort.name, l10n.folderSortName),
          (FolderSort.date, l10n.folderSortDate),
          (FolderSort.size, l10n.folderSortSize),
        ])
          SbMenuItem(
            key: Key('folder-sort-${sort.name}'),
            label: word,
            checked: view.sort == sort,
            onSelected: () => choose(() => views.sortBy(sort)),
          ),
        SbMenuItem(
          key: const Key('folder-hidden'),
          label: l10n.folderShowHidden,
          checked: view.showHidden,
          groupStart: true,
          onSelected: () => choose(views.toggleHidden),
        ),
        for (final (layout, word) in [
          (FolderLayout.list, l10n.folderViewList),
          (FolderLayout.grid, l10n.folderViewGrid),
        ])
          SbMenuItem(
            key: Key('folder-view-${layout.name}'),
            label: word,
            checked: view.layout == layout,
            groupStart: layout == FolderLayout.list,
            onSelected: () => choose(() => views.showAs(layout)),
          ),
      ],
    );

    final search = _SearchField(
      controller: _query,
      autofocus: !cupertino,
      onChanged: (_) => setState(() {}),
      onClose: cupertino ? null : _closeSearch,
    );

    final Widget bar;
    if (cupertino) {
      bar = CupertinoSliverNavigationBar(
        key: const Key('large-title'),
        leading: _Back(above: above),
        automaticallyImplyLeading: false,
        automaticallyImplyTitle: false,
        transitionBetweenRoutes: false,
        backgroundColor: c.background,
        border: null,
        padding: const EdgeInsetsDirectional.only(start: 0, end: 4),
        largeTitle: _Title(name: name, above: above, large: true),
        middle: _Title(name: name, above: above, large: false),
        alwaysShowMiddle: false,
        trailing: menu,
        bottom: PreferredSize(preferredSize: const Size.fromHeight(_searchHeight), child: search),
        bottomMode: NavigationBarBottomMode.automatic,
      );
    } else {
      bar = SliverAppBar.medium(
        key: const Key('large-title'),
        pinned: true,
        leading: _Back(above: above),
        automaticallyImplyLeading: false,
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        foregroundColor: c.text,
        title: _Title(name: name, above: above, large: false),
        actions: [
          if (!_searching)
            IconButton(
              key: const Key('folder-search-open'),
              tooltip: l10n.folderSearch,
              onPressed: () => setState(() => _searching = true),
              icon: Icon(Icons.search_rounded, color: c.textMuted),
            ),
          menu,
          const SizedBox(width: 4),
        ],
        bottom: _searching ? PreferredSize(preferredSize: const Size.fromHeight(64), child: search) : null,
      );
    }

    final List<Widget> body;
    if (folder.hasError) {
      final e = folder.error;
      final problem = e is FileFailure ? e.problem : FileProblem.other;
      body = [
        SliverFillRemaining(
          child: FileProblemView(
            problem: problem,
            title: l10n.folderProblem(problem.name),
            onRetry: () => unawaited(_refresh()),
          ),
        ),
      ];
    } else if (items == null || matches == null) {
      body = [
        SliverFillRemaining(
          child: LoadingSlot(
            label: l10n.folderLoading,
            onRetry: () => unawaited(_refresh()),
            child: const _FolderSkeleton(),
          ),
        ),
      ];
    } else if (items.isEmpty) {
      body = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyFolder(
            onlyHidden: folder.value!.items.isNotEmpty,
            onShowHidden: () => choose(views.toggleHidden),
          ),
        ),
      ];
    } else if (matches.isEmpty) {
      body = [SliverFillRemaining(hasScrollBody: false, child: _NoMatch(query: query.trim()))];
    } else {
      body = _entries(folder.value!, matches, view.layout);
    }

    final list = CustomScrollView(
      key: const Key('folder-scroll'),
      controller: scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        bar,
        ...body,
        // On iOS: room enough below a short folder for the list to scroll the search field out of sight.
        if (cupertino)
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final short = constraints.viewportMainAxisExtent + _searchHeight - constraints.precedingScrollExtent;
              return SliverToBoxAdapter(child: SizedBox(height: short > 0 ? short : 0));
            },
          ),
      ],
    );

    return Scaffold(
      key: const Key('folder-screen'),
      backgroundColor: c.background,
      body: AdaptiveSafeArea(
        bottom: false,
        child: RefreshSlot(
          // The entries' list, and the inner list of a problem or a skeleton.
          notificationPredicate: (n) => n.depth <= 1,
          onRefresh: _refresh,
          child: list,
        ),
      ),
    );
  }

  /// The entries as rows or tiles, then a foot: how many, and, when the box listed only the first ones, that it did.
  List<Widget> _entries(Folder folder, List<FolderItem> items, FolderLayout layout) {
    final foot = SliverToBoxAdapter(
      child: Column(
        children: [
          _Foot(folder: folder, shown: items.length),
          const RefreshStamp(),
        ],
      ),
    );
    if (layout == FolderLayout.list) {
      return [
        SliverPadding(
          key: const Key('folder-list'),
          padding: const EdgeInsets.only(top: 4),
          sliver: SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, i) => _EntryRow(item: items[i], agentId: widget.agentId),
          ),
        ),
        foot,
      ];
    }
    return [
      SliverPadding(
        key: const Key('folder-grid'),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 124,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.74,
          ),
          itemCount: items.length,
          itemBuilder: (context, i) => _EntryTile(item: items[i], agentId: widget.agentId),
        ),
      ),
      foot,
    ];
  }
}

/// A crumb's or a title's words: the home is "Home".
String _label(BuildContext context, String label) => label == '~' ? context.l10n.folderHome : label;

/// Back, as the system's: a tap goes back one page (to the sysop when there is none); a long press shows the folders
/// above this one, as iOS's Back shows its history.
class _Back extends StatelessWidget {
  const _Back({required this.above});

  final List<SbMenuItem> above;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    void back() => context.canPop() ? context.pop() : context.go('/');
    return AdaptiveMenuAnchor(
      items: above,
      builder: (context, open) {
        final VoidCallback? path = above.isEmpty
            ? null
            : () {
                unawaited(HapticFeedback.mediumImpact());
                open();
              };
        return Semantics(
          button: true,
          label: context.l10n.back,
          onLongPressHint: path == null ? null : context.l10n.folderPathHint,
          excludeSemantics: true,
          onTap: back,
          onLongPress: path,
          child: IconButton(
            key: const Key('back'),
            icon: SbIcon('back', color: isCupertino(context) ? c.accent : c.textMuted),
            onPressed: back,
            onLongPress: path,
          ),
        );
      },
    );
  }
}

/// The folder's name as the navigation title; when there are folders above it, a tap on it lists them (with a small
/// chevron that says so), as iOS's title menu does.
class _Title extends StatelessWidget {
  const _Title({required this.name, required this.above, required this.large});

  final String name;
  final List<SbMenuItem> above;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final style = large
        ? SbTheme.sans(
            fontSize: 32,
            height: 38 / 32,
            fontWeight: FontWeight.w700,
            color: c.text,
          ).copyWith(letterSpacing: -0.6)
        : SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text);
    final text = Text(
      name,
      key: large || !isCupertino(context) ? const Key('folder-title') : null,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (above.isEmpty) return Semantics(header: true, child: text);
    return AdaptiveMenuAnchor(
      items: above,
      builder: (context, open) => Semantics(
        button: true,
        header: true,
        label: name,
        hint: context.l10n.folderPathHint,
        excludeSemantics: true,
        onTap: open,
        child: GestureDetector(
          key: large || !isCupertino(context) ? const Key('folder-title-menu') : null,
          behavior: HitTestBehavior.opaque,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            open();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: text),
                SizedBox(width: large ? 6 : 4),
                SbIcon('chev-down', size: large ? 18 : 14, color: c.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The search field, in the platform's idiom: iOS's rounded field with its clear button (under the large title), or a
/// Material filled search bar under the app bar with a button that closes it ([onClose]). It filters as the person
/// types.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged, this.onClose, this.autofocus = false});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClose;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final style = SbTheme.sans(fontSize: 16, height: 22 / 16, color: c.text);
    final hint = SbTheme.sans(fontSize: 16, height: 22 / 16, color: c.textDim);
    if (isCupertino(context)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: CupertinoSearchTextField(
          key: const Key('folder-search'),
          controller: controller,
          placeholder: l10n.folderSearch,
          style: style,
          placeholderStyle: hint,
          backgroundColor: c.surfaceRaised,
          itemColor: c.textMuted,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: const Icon(Icons.cancel_rounded),
          autocorrect: false,
          onChanged: onChanged,
          onSuffixTap: () {
            controller.clear();
            onChanged('');
          },
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: TextField(
        key: const Key('folder-search'),
        controller: controller,
        autofocus: autofocus,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        autocorrect: false,
        style: style,
        decoration: InputDecoration(
          hintText: l10n.folderSearch,
          hintStyle: hint,
          filled: true,
          fillColor: c.surfaceRaised,
          prefixIcon: Icon(Icons.search_rounded, color: c.textMuted),
          suffixIcon: IconButton(
            key: const Key('folder-search-close'),
            tooltip: l10n.folderSearchClose,
            icon: Icon(Icons.close_rounded, color: c.textMuted),
            onPressed: onClose,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
        ),
      ),
    );
  }
}

/// Goes to [target], one of the current folder's ancestors: back down the pages the person came by when the folder is
/// among them (as a pop, so it animates back), otherwise pushed.
void _goUpTo(BuildContext context, String target, {String? agentId}) {
  final router = GoRouter.of(context);
  final config = router.routerDelegate.currentConfiguration;
  final locations = [config.uri, for (final m in pushedMatches(config.matches)) m.matches.uri];
  var pops = 0;
  for (final at in locations.reversed) {
    final folder = at.path == Routes.filesBrowse ? at.queryParameters['path'] ?? '~' : null;
    if (folder == target) {
      var left = pops;
      Navigator.of(context).popUntil((_) => left-- <= 0);
      return;
    }
    if (folder == null || !isWithin(folder, target)) break;
    pops++;
  }
  unawaited(context.push(Routes.filesBrowseAt(target, agentId: agentId)));
}

/// The pages pushed on the router, in order, also those inside a shell route (the app's routes all are, for two panes).
Iterable<ImperativeRouteMatch> pushedMatches(List<RouteMatchBase> matches) sync* {
  for (final m in matches) {
    if (m is ImperativeRouteMatch) yield m;
    if (m is ShellRouteMatch) yield* pushedMatches(m.matches);
  }
}

/// A tap opens the entry: a folder pushes its page, a file the viewer.
void _open(BuildContext context, FolderItem item, String? agentId) {
  unawaited(
    context.push(item.isFolder ? Routes.filesBrowseAt(item.path, agentId: agentId) : Routes.fileView(item.path)),
  );
}

/// Where the system's share sheet points from: the widget of [context] (a row, a swipe action), on an iPad.
Rect? _originOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size;
}

/// Copies the entry's path, and says so.
Future<void> _copyPath(BuildContext context, FolderItem item) async {
  final l10n = context.l10n;
  await ProviderScope.containerOf(context, listen: false).read(linkActionsProvider).copy(item.path);
  if (context.mounted) sayBriefly(context, l10n.viewerCopied);
}

/// Shares the entry through the system's sheet: a file itself, a folder its path.
Future<void> _share(BuildContext context, FolderItem item, {Rect? origin}) async {
  final l10n = context.l10n;
  final container = ProviderScope.containerOf(context, listen: false);
  final from = origin ?? _originOf(context);
  if (item.isFolder) {
    await container.read(linkActionsProvider).share(item.path, origin: from);
    return;
  }
  try {
    await container.read(fileSharerProvider).share(item.path, item.name, origin: from);
  } on Object {
    if (context.mounted) sayBriefly(context, l10n.viewerShareFailed);
  }
}

enum _EntryAction { copy, share, tell }

/// A long press: a light haptic, then the platform's action sheet with the entry's name and path: Copy path, Share
/// (the file itself through the system's sheet; a folder's path), Tell the sysop about this.
Future<void> _entrySheet(BuildContext context, FolderItem item, String? agentId) async {
  unawaited(HapticFeedback.lightImpact());
  final l10n = context.l10n;
  final origin = _originOf(context);
  final chosen = await showActionSheet<_EntryAction>(
    context,
    title: item.name,
    message: item.path,
    actions: [
      SbAction(label: l10n.viewerCopyPath, value: _EntryAction.copy, key: const Key('folder-copy-path')),
      SbAction(
        label: item.isFolder ? l10n.linkSharePath : l10n.viewerShare,
        value: _EntryAction.share,
        key: const Key('folder-share'),
      ),
      SbAction(label: l10n.linkTellSysop, value: _EntryAction.tell, key: const Key('folder-tell-sysop')),
    ],
  );
  if (chosen == null || !context.mounted) return;
  switch (chosen) {
    case _EntryAction.copy:
      await _copyPath(context, item);
    case _EntryAction.share:
      await _share(context, item, origin: origin);
    case _EntryAction.tell:
      await tellSysopAbout(context, item.path, agentId: agentId);
  }
}

/// What an entry says under its name: a folder its date, a file its size and date.
String _meta(BuildContext context, FolderItem item) {
  final when = _when(context, item.mtime);
  return item.isFolder ? when : '${formatSize(item.size)} · $when';
}

/// A date as a file list writes it: the time today, the day this year, the day and year before.
String _when(BuildContext context, DateTime at) {
  final tag = Localizations.localeOf(context).toLanguageTag();
  final local = at.toLocal();
  final now = DateTime.now();
  if (local.year == now.year && local.month == now.month && local.day == now.day) {
    return DateFormat.Hm(tag).format(local);
  }
  if (local.year == now.year) return DateFormat.MMMd(tag).format(local);
  return DateFormat.yMMMd(tag).format(local);
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.item, required this.agentId});

  final FolderItem item;
  final String? agentId;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final meta = _meta(context, item);
    // Swiped right: Tell the sysop; swiped left: Share and Copy path (as Mail and Files put the common ones).
    return SwipeRow(
      background: c.background,
      fullSwipeLeading: false,
      leading: [
        SwipeAction(
          key: Key('folder-swipe-tell-${item.name}'),
          label: l10n.folderSwipeSysop,
          semanticLabel: l10n.linkTellSysop,
          icon: Icons.chat_bubble_outline_rounded,
          color: c.accent,
          onTap: (ctx) => unawaited(tellSysopAbout(ctx, item.path, agentId: agentId)),
        ),
      ],
      trailing: [
        SwipeAction(
          key: Key('folder-swipe-share-${item.name}'),
          label: l10n.viewerShare,
          semanticLabel: item.isFolder ? l10n.linkSharePath : l10n.viewerShare,
          icon: shareIcon(context),
          color: c.success,
          onTap: (ctx) => unawaited(_share(ctx, item)),
        ),
        SwipeAction(
          key: Key('folder-swipe-copy-${item.name}'),
          label: l10n.folderSwipeCopy,
          semanticLabel: l10n.viewerCopyPath,
          icon: Icons.content_copy_rounded,
          color: c.textMuted,
          onTap: (ctx) => unawaited(_copyPath(ctx, item)),
        ),
      ],
      child: Semantics(
        button: true,
        container: true,
        label: '${item.name}, $meta',
        excludeSemantics: true,
        onTap: () => _open(context, item, agentId),
        onLongPress: () => unawaited(_entrySheet(context, item, agentId)),
        onLongPressHint: l10n.folderActions,
        child: Builder(
          builder: (row) => InkWell(
            key: Key('folder-entry-${item.name}'),
            onTap: () => _open(row, item, agentId),
            onLongPress: () => unawaited(_entrySheet(row, item, agentId)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                child: Row(
                  children: [
                    _Picture(item: item, size: 40, radius: 9),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.sans(
                              fontSize: 15,
                              height: 20 / 15,
                              fontWeight: FontWeight.w500,
                              color: item.hidden ? c.textMuted : c.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim),
                          ),
                        ],
                      ),
                    ),
                    if (item.isFolder) Icon(Icons.chevron_right_rounded, size: 22, color: c.textDim),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.item, required this.agentId});

  final FolderItem item;
  final String? agentId;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final meta = _meta(context, item);
    return Semantics(
      button: true,
      container: true,
      label: '${item.name}, $meta',
      excludeSemantics: true,
      onTap: () => _open(context, item, agentId),
      onLongPress: () => unawaited(_entrySheet(context, item, agentId)),
      onLongPressHint: context.l10n.folderActions,
      child: Builder(
        builder: (tile) => InkWell(
          key: Key('folder-entry-${item.name}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _open(tile, item, agentId),
          onLongPress: () => unawaited(_entrySheet(tile, item, agentId)),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                AspectRatio(aspectRatio: 1, child: _Picture(item: item, radius: 12)),
                const SizedBox(height: 6),
                Text(
                  item.name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.sans(
                    fontSize: 12.5,
                    height: 16 / 12.5,
                    fontWeight: FontWeight.w500,
                    color: item.hidden ? c.textMuted : c.text,
                  ),
                ),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.mono(fontSize: 10.5, height: 14 / 10.5, color: c.textDim),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An entry's picture: a small image's own thumbnail (its bytes, decoded at the size drawn), else its kind's icon on
/// a tinted square.
class _Picture extends ConsumerWidget {
  const _Picture({required this.item, this.size, required this.radius});

  final FolderItem item;

  /// Square side; null fills the space it is given.
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final tint = item.isFolder ? c.warning : (item.kind == FolderItemKind.image ? c.success : c.accent);
    Widget icon(BoxConstraints box) => Container(
      color: tint.withValues(alpha: 0.14),
      alignment: Alignment.center,
      child: Icon(_iconOf(item.kind), size: (box.maxWidth.isFinite ? box.maxWidth : 40) * 0.5, color: tint),
    );
    final picture = LayoutBuilder(
      builder: (context, box) {
        if (!item.thumbnail) return icon(box);
        final bytes = ref.watch(fileBytesProvider(item.path)).value;
        if (bytes == null) return icon(box);
        final px = ((box.maxWidth.isFinite ? box.maxWidth : 40) * MediaQuery.devicePixelRatioOf(context)).round();
        return Image.memory(
          bytes,
          key: Key('folder-thumb-${item.name}'),
          fit: BoxFit.cover,
          cacheWidth: px,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => icon(box),
        );
      },
    );
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: picture),
    );
  }

  static IconData _iconOf(FolderItemKind kind) => switch (kind) {
    FolderItemKind.folder => Icons.folder_rounded,
    FolderItemKind.image => Icons.image_outlined,
    FolderItemKind.markdown => Icons.article_outlined,
    FolderItemKind.code => Icons.code_rounded,
    FolderItemKind.table => Icons.table_chart_outlined,
    FolderItemKind.json => Icons.data_object_rounded,
    FolderItemKind.document => Icons.description_outlined,
    FolderItemKind.media => Icons.play_circle_outline_rounded,
    FolderItemKind.other => Icons.insert_drive_file_outlined,
  };
}

/// Under the entries, as the Files app has it: how many there are, and, when the box listed only the first ones, how
/// many more it left out.
class _Foot extends StatelessWidget {
  const _Foot({required this.folder, required this.shown});

  final Folder folder;
  final int shown;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final more = folder.omitted == 0
        ? null
        : (folder.omittedAtLeast ? l10n.folderOmittedAtLeast(folder.omitted) : l10n.folderOmitted(folder.omitted));
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        children: [
          Text(
            l10n.folderItems(shown),
            key: const Key('folder-count'),
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textDim),
          ),
          if (folder.truncated)
            Text(
              [l10n.folderTruncated(folder.items.length), ?more].join(' · '),
              key: const Key('folder-truncated'),
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
            ),
        ],
      ),
    );
  }
}

/// In place of the entries, centred: an icon, what is the matter, and maybe a line under it and a button.
class _Nothing extends StatelessWidget {
  const _Nothing({super.key, required this.icon, required this.title, this.hint, this.action});

  final IconData icon;
  final String title;
  final String? hint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 64),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 40, color: c.textDim),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, color: c.text),
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

/// Nothing to show: an empty folder, or one with only hidden files (and the way to show them).
class _EmptyFolder extends StatelessWidget {
  const _EmptyFolder({required this.onlyHidden, required this.onShowHidden});

  final bool onlyHidden;
  final VoidCallback onShowHidden;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _Nothing(
      key: const Key('folder-empty'),
      icon: Icons.folder_open_rounded,
      title: onlyHidden ? l10n.folderOnlyHidden : l10n.folderEmpty,
      action: onlyHidden
          ? FilledButton.tonal(
              key: const Key('folder-show-hidden'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: onShowHidden,
              child: Text(l10n.folderShowHidden),
            )
          : null,
    );
  }
}

/// The folder has entries, but none whose name holds what the person searched.
class _NoMatch extends StatelessWidget {
  const _NoMatch({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) => _Nothing(
    key: const Key('folder-no-match'),
    icon: Icons.search_off_rounded,
    title: context.l10n.folderNoMatch(query),
    hint: context.l10n.folderNoMatchHint,
  );
}

/// While the folder loads: the shape of its rows, still.
class _FolderSkeleton extends StatelessWidget {
  const _FolderSkeleton();

  static const _widths = [0.42, 0.3, 0.55, 0.36, 0.48, 0.26, 0.6];

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget bar(double w, double h) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: w,
      child: Container(
        height: h,
        decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(5)),
      ),
    );
    return Semantics(
      label: context.l10n.folderLoading,
      child: ListView(
        key: const Key('folder-skeleton'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 4),
        children: [
          for (final w in _widths)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(9)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [bar(w, 13), const SizedBox(height: 7), bar(w * 0.6, 9)],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
