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
import '../application/file_viewer.dart';
import '../application/folder_browser.dart';
import '../domain/file_doc.dart';
import '../domain/folder.dart';
import 'file_states.dart';

/// A folder of the box, pushed as its own page (a subfolder pushes another; Back and the edge swipe go up the way the
/// person came down): its name and how much it holds, the grid or list toggle on the right, the breadcrumbs (a tap
/// goes back up to that folder), the order (name or date) and the hidden files toggle, then its entries. A tap opens
/// a folder or the file in the viewer; a long press gives the entry's action sheet (Copy path, Share, Tell the sysop).
/// Pull down to read it again. [agentId], when the browser was opened from an agent's Lens, is who the sysop hears
/// about.
class FolderScreen extends ConsumerWidget {
  const FolderScreen({super.key, required this.path, this.agentId});

  final String path;
  final String? agentId;

  Future<void> _refresh(WidgetRef ref) async {
    unawaited(HapticFeedback.lightImpact());
    ref.invalidate(folderProvider(path));
    try {
      await ref.read(folderProvider(path).future);
    } on Object {
      // The error is shown in place of the entries.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final folder = ref.watch(folderProvider(path));
    final view = ref.watch(folderViewProvider);
    final views = ref.read(folderViewProvider.notifier);
    final shown = folder.value?.path ?? path;
    final crumbs = folderCrumbs(shown);
    final items = folder.value == null
        ? null
        : arrangeFolder(folder.value!.items, sort: view.sort, showHidden: view.showHidden);

    final Widget body;
    if (folder.hasError) {
      final e = folder.error;
      final problem = e is FileFailure ? e.problem : FileProblem.other;
      body = FileProblemView(
        problem: problem,
        title: l10n.folderProblem(problem.name),
        onRetry: () => unawaited(_refresh(ref)),
      );
    } else if (items == null) {
      body = LoadingSlot(
        label: l10n.folderLoading,
        onRetry: () => unawaited(_refresh(ref)),
        child: const _FolderSkeleton(),
      );
    } else if (items.isEmpty) {
      body = _EmptyFolder(
        onlyHidden: folder.value!.items.isNotEmpty,
        onShowHidden: () {
          unawaited(HapticFeedback.selectionClick());
          views.toggleHidden();
        },
      );
    } else {
      body = _Entries(folder: folder.value!, items: items, layout: view.layout, agentId: agentId);
    }

    final grid = view.layout == FolderLayout.grid;
    return Scaffold(
      key: const Key('folder-screen'),
      backgroundColor: c.background,
      body: AdaptiveSafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenHead(
              title: _label(context, crumbs.isEmpty ? shown : crumbs.last.label),
              titleKey: const Key('folder-title'),
              after: [if (items != null) TextSpan(text: l10n.folderItems(items.length))],
              trailing: IconButton(
                key: const Key('folder-layout'),
                tooltip: grid ? l10n.folderShowList : l10n.folderShowGrid,
                constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                onPressed: () {
                  unawaited(HapticFeedback.selectionClick());
                  views.toggleLayout();
                },
                icon: Icon(grid ? Icons.view_list_rounded : Icons.grid_view_rounded, size: 22, color: c.textMuted),
              ),
            ),
            _Crumbs(crumbs: crumbs, agentId: agentId),
            _Controls(view: view),
            Divider(height: 1, thickness: 1, color: c.separator),
            Expanded(
              child: RefreshIndicator.adaptive(
                key: const Key('folder-refresh'),
                color: c.accent,
                onRefresh: () => _refresh(ref),
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A crumb's or a title's words: the home is "Home".
String _label(BuildContext context, String label) => label == '~' ? context.l10n.folderHome : label;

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

/// The breadcrumbs, scrolled to their end: each ancestor a 44 px target, the folder itself last and bold.
class _Crumbs extends StatelessWidget {
  const _Crumbs({required this.crumbs, required this.agentId});

  final List<FolderCrumb> crumbs;
  final String? agentId;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return SizedBox(
      height: 44,
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          key: const Key('folder-crumbs'),
          scrollDirection: Axis.horizontal,
          reverse: true,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          // Short crumbs start at the left; long ones scroll, their end (the folder itself) in view.
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth - 20),
            child: Row(
              children: [
                for (final (i, crumb) in crumbs.indexed) ...[
                  if (i > 0) Icon(Icons.chevron_right_rounded, size: 16, color: c.textDim),
                  if (i == crumbs.length - 1)
                    Semantics(
                      header: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          _label(context, crumb.label),
                          style: SbTheme.mono(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.text),
                        ),
                      ),
                    )
                  else
                    InkWell(
                      key: Key('folder-crumb-${crumb.path}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _goUpTo(context, crumb.path, agentId: agentId),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              _label(context, crumb.label),
                              style: SbTheme.mono(fontSize: 12.5, fontWeight: FontWeight.w500, color: c.accent),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The order (a segmented control: the platform's own) and the hidden files toggle.
class _Controls extends ConsumerWidget {
  const _Controls({required this.view});

  final FolderView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final views = ref.read(folderViewProvider.notifier);
    void sort(FolderSort? s) {
      if (s == null || s == view.sort) return;
      unawaited(HapticFeedback.selectionClick());
      views.sortBy(s);
    }

    final Widget order = isCupertino(context)
        ? CupertinoSlidingSegmentedControl<FolderSort>(
            key: const Key('folder-sort'),
            groupValue: view.sort,
            onValueChanged: sort,
            children: {
              FolderSort.name: _SortWord(l10n.folderSortName),
              FolderSort.date: _SortWord(l10n.folderSortDate),
            },
          )
        : SegmentedButton<FolderSort>(
            key: const Key('folder-sort'),
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.padded,
              selectedBackgroundColor: c.accentBg,
              selectedForegroundColor: c.accent,
              foregroundColor: c.textMuted,
              side: BorderSide(color: c.separatorStrong),
            ),
            segments: [
              ButtonSegment(value: FolderSort.name, label: _SortWord(l10n.folderSortName)),
              ButtonSegment(value: FolderSort.date, label: _SortWord(l10n.folderSortDate)),
            ],
            selected: {view.sort},
            onSelectionChanged: (s) => sort(s.first),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 12, 6),
      child: Row(
        children: [
          Semantics(label: l10n.folderSortBy, container: true, child: order),
          const Spacer(),
          FilterChip(
            key: const Key('folder-hidden'),
            selected: view.showHidden,
            showCheckmark: true,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            selectedColor: c.accentBg,
            checkmarkColor: c.accent,
            backgroundColor: c.background,
            side: BorderSide(color: view.showHidden ? c.accentBg : c.separatorStrong),
            label: Text(
              l10n.folderHidden,
              style: SbTheme.sans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: view.showHidden ? c.accent : c.textMuted,
              ),
            ),
            onSelected: (_) {
              unawaited(HapticFeedback.selectionClick());
              views.toggleHidden();
            },
          ),
        ],
      ),
    );
  }
}

class _SortWord extends StatelessWidget {
  const _SortWord(this.word);

  final String word;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Text(word, style: SbTheme.sans(fontSize: 13, fontWeight: FontWeight.w500)),
  );
}

/// The entries as rows or tiles, and, when the box listed only the first ones, a foot that says so.
class _Entries extends StatelessWidget {
  const _Entries({required this.folder, required this.items, required this.layout, required this.agentId});

  final Folder folder;
  final List<FolderItem> items;
  final FolderLayout layout;
  final String? agentId;

  @override
  Widget build(BuildContext context) {
    final foot = folder.truncated ? _TruncatedFoot(folder: folder) : null;
    if (layout == FolderLayout.list) {
      return ListView.builder(
        key: const Key('folder-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 4, bottom: 32),
        itemCount: items.length + (foot == null ? 0 : 1),
        itemBuilder: (context, i) => i == items.length ? foot! : _EntryRow(item: items[i], agentId: agentId),
      );
    }
    return CustomScrollView(
      key: const Key('folder-grid'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 124,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.74,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) => _EntryTile(item: items[i], agentId: agentId),
          ),
        ),
        if (foot != null) SliverToBoxAdapter(child: foot),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

/// A tap opens the entry: a folder pushes its page, a file the viewer.
void _open(BuildContext context, FolderItem item, String? agentId) {
  unawaited(
    context.push(item.isFolder ? Routes.filesBrowseAt(item.path, agentId: agentId) : Routes.fileView(item.path)),
  );
}

enum _EntryAction { copy, share, tell }

/// A long press: a light haptic, then the platform's action sheet with the entry's name and path: Copy path, Share
/// (the file itself through the system's sheet; a folder's path), Tell the sysop about this.
Future<void> _entrySheet(BuildContext context, FolderItem item, String? agentId) async {
  unawaited(HapticFeedback.lightImpact());
  final l10n = context.l10n;
  final container = ProviderScope.containerOf(context, listen: false);
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size;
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
  final actions = container.read(linkActionsProvider);
  switch (chosen) {
    case _EntryAction.copy:
      await actions.copy(item.path);
      if (context.mounted) sayBriefly(context, l10n.viewerCopied);
    case _EntryAction.share when item.isFolder:
      await actions.share(item.path, origin: origin);
    case _EntryAction.share:
      try {
        await container.read(fileSharerProvider).share(item.path, item.name, origin: origin);
      } on Object {
        if (context.mounted) sayBriefly(context, l10n.viewerShareFailed);
      }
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
    final meta = _meta(context, item);
    return Semantics(
      button: true,
      container: true,
      label: '${item.name}, $meta',
      excludeSemantics: true,
      onLongPressHint: context.l10n.folderActions,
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

/// The box listed only the folder's first entries: say how many, and that there are more.
class _TruncatedFoot extends StatelessWidget {
  const _TruncatedFoot({required this.folder});

  final Folder folder;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final more = folder.omitted == 0
        ? null
        : (folder.omittedAtLeast ? l10n.folderOmittedAtLeast(folder.omitted) : l10n.folderOmitted(folder.omitted));
    return Padding(
      key: const Key('folder-truncated'),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Text(
        [l10n.folderTruncated(folder.items.length), ?more].join(' · '),
        textAlign: TextAlign.center,
        style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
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
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, box) => ListView(
        key: const Key('folder-empty'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight * 0.8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.folder_open_rounded, size: 40, color: c.textDim),
                const SizedBox(height: 16),
                Text(
                  onlyHidden ? l10n.folderOnlyHidden : l10n.folderEmpty,
                  textAlign: TextAlign.center,
                  style: SbTheme.sans(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, color: c.text),
                ),
                if (onlyHidden) ...[
                  const SizedBox(height: 20),
                  FilledButton.tonal(
                    key: const Key('folder-show-hidden'),
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: onShowHidden,
                    child: Text(l10n.folderShowHidden),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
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
