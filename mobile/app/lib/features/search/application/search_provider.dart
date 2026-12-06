import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/storage/local_cache.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/sessions.dart';
import '../../files/application/folder_browser.dart';
import '../../files/domain/folder.dart';
import '../../hub/application/box_hub_provider.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/domain/sysop_home.dart';
import '../domain/palette_match.dart';
import '../domain/search_entry.dart';

/// Maximum number of recent search selections remembered on this device.
const maxSearchRecents = 6;

/// One section of search results shown on the native search screen.
final class SearchSectionGroup {
  const SearchSectionGroup({required this.section, required this.items});

  final SearchSection section;
  final List<RankedItem<SearchEntry>> items;
}

/// Persisted list of recently opened search entry IDs (newest first).
final searchRecentsProvider = NotifierProvider<SearchRecents, List<String>>(SearchRecents.new);

class SearchRecents extends Notifier<List<String>> {
  @override
  List<String> build() {
    unawaited(_load());
    return const [];
  }

  Future<void> _load() async {
    final raw = await ref.read(localCacheStoreProvider).read(searchRecentsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final ids = [
          for (final item in decoded)
            if (item is String && item.isNotEmpty) item,
        ];
        if (ref.mounted && state.isEmpty && ids.isNotEmpty) {
          state = ids.take(maxSearchRecents).toList(growable: false);
        }
      }
    } on Object {
      // Ignore malformed cache.
    }
  }

  /// Records [entryId] as the most recent selection and persists it.
  void record(String entryId) {
    final next = [
      entryId,
      for (final id in state)
        if (id != entryId) id,
    ].take(maxSearchRecents).toList(growable: false);
    state = next;
    unawaited(ref.read(localCacheStoreProvider).write(searchRecentsKey, jsonEncode(next)));
  }
}

/// The most repositories whose top folder search lists (`files/list`, one call each).
const maxSearchedRepos = 8;

/// The files and folders at the top of each repository home lists (dot files left out), for search to find by name
/// (and for a recent one to show again). Read while the search screen is open; a repository the box cannot list adds
/// nothing.
final searchFilesProvider = Provider.autoDispose<List<FolderItem>>((ref) {
  if (!ref.watch(boxHubProvider).files.isPresent) return const [];
  final groups = ref.watch(sessionsProvider.select((s) => s?.groups ?? const <SessionGroup>[]));
  return [
    for (final g in groups.take(maxSearchedRepos))
      ...?ref.watch(folderProvider(g.path)).value?.items.where((i) => !i.hidden),
  ];
});

/// Builds the full bilingual searchable catalog from the box's current sessions, sysop state, and capabilities.
List<SearchEntry> buildSearchEntries({
  required Sessions? sessions,
  required SysopHome? home,
  required BoxHub hub,
  required AppLocalizations l10n,
  List<FolderItem> files = const [],
}) {
  final entries = <SearchEntry>[];

  // 1. Agents (in repo order, as shown on home).
  if (sessions != null) {
    for (final group in sessions.groups) {
      for (final row in group.rows) {
        final card = row.card;
        final subParts = [
          group.name,
          if (card.branch != null && card.branch!.isNotEmpty) card.branch!,
          if (row.detail.isNotEmpty) row.detail,
        ];
        entries.add(
          SearchEntry(
            id: 'agent:${card.agentId}',
            section: SearchSection.agents,
            title: card.title,
            subtitle: subParts.join(' · '),
            keywords: '${group.name} ${card.kindName} ${card.branch ?? ''} agent agente tab aba',
            target: AgentSearchTarget(card),
            sprite: card.sprite,
          ),
        );
      }
    }

    // 2. Shells.
    for (final shell in sessions.shells) {
      entries.add(
        SearchEntry(
          id: 'shell:${shell.agentId}',
          section: SearchSection.shells,
          title: shell.title,
          subtitle: shell.message ?? '',
          keywords: '${shell.message ?? ''} ${shell.branch ?? ''} shell terminal bash tab aba',
          target: ShellSearchTarget(shell),
          sprite: shell.sprite,
        ),
      );
    }

    // 3. Parked sessions.
    for (final parked in sessions.parked) {
      entries.add(
        SearchEntry(
          id: 'parked:${parked.pinId}',
          section: SearchSection.parked,
          title: parked.title,
          subtitle: parked.place,
          keywords: '${parked.place} parked park resume wake pausada retomar continuar',
          target: ParkedSearchTarget(parked),
          sprite: parked.sprite,
        ),
      );
    }

    // 4. Repositories (New agent here).
    for (final group in sessions.groups) {
      entries.add(
        SearchEntry(
          id: 'repo:${group.folderId}',
          section: SearchSection.repos,
          title: l10n.searchNewAgentIn(group.name),
          subtitle: group.path,
          keywords:
              '${group.name} ${group.path} open new agent repository project repo worktree abrir novo agente repositório projeto',
          target: RepoNewAgentTarget(group),
        ),
      );
    }
  }

  // 5. Files and folders at the top of the repositories.
  for (final file in files) {
    final folder = file.kind == FolderItemKind.folder;
    final at = file.path.lastIndexOf('/');
    entries.add(
      SearchEntry(
        id: 'file:${file.path}',
        section: SearchSection.files,
        title: file.name,
        subtitle: at > 0 ? file.path.substring(0, at) : file.path,
        keywords: folder ? 'folder directory pasta diretório' : 'file arquivo',
        target: FileSearchTarget(file),
      ),
    );
  }

  // 6. Built-in app actions (New session, Previews, Usage, New conversation, Stop the sysop).
  entries.add(
    SearchEntry(
      id: 'action:new_session',
      section: SearchSection.actions,
      title: l10n.searchActionNewSession,
      subtitle: l10n.searchActionNewSessionSub,
      keywords: 'new session agent shell spawn open start nova sessão novo agente criar abrir iniciar',
      target: const ActionSearchTarget(SearchActionId.newSession),
    ),
  );

  if (hub.previews.isPresent) {
    entries.add(
      SearchEntry(
        id: 'action:previews',
        section: SearchSection.actions,
        title: l10n.searchActionPreviews,
        subtitle: l10n.searchActionPreviewsSub,
        keywords: 'previews preview server port dev site servidor porta site dev visualizar',
        target: const ActionSearchTarget(SearchActionId.previews),
      ),
    );
  }

  if (hub.usage.isPresent) {
    entries.add(
      SearchEntry(
        id: 'action:usage',
        section: SearchSection.actions,
        title: l10n.searchActionUsage,
        subtitle: l10n.searchActionUsageSub,
        keywords: 'usage cost tokens spend money price uso custo gasto tokens preço dinheiro',
        target: const ActionSearchTarget(SearchActionId.usage),
      ),
    );
  }

  if (home?.hasSysop ?? true) {
    entries
      ..add(
        SearchEntry(
          id: 'action:new_conversation',
          section: SearchSection.actions,
          title: l10n.searchActionNewConversation,
          subtitle: l10n.searchActionNewConversationSub,
          keywords: 'new conversation reset clear sysop nova conversa reiniciar limpar',
          target: const ActionSearchTarget(SearchActionId.newConversation),
          isDestructive: true,
        ),
      )
      ..add(
        SearchEntry(
          id: 'action:stop_sysop',
          section: SearchSection.actions,
          title: l10n.searchActionStopSysop,
          subtitle: l10n.searchActionStopSysopSub,
          keywords: 'stop sysop cancel abort halt parar cancelar interromper',
          target: const ActionSearchTarget(SearchActionId.stopSysop),
          isDestructive: true,
        ),
      );
  }

  return entries;
}

/// Groups [catalog] into display sections for [query]. When [query] is empty, any matching [recentIds] appear first in
/// a [SearchSection.recent] section, followed by the full catalog by section. When [query] is non-empty, items are
/// ranked with [rankItems] and grouped by their native section.
List<SearchSectionGroup> groupSearchResults({
  required List<SearchEntry> catalog,
  required List<String> recentIds,
  required String query,
}) {
  final trimmed = query.trim();
  const order = [
    SearchSection.agents,
    SearchSection.shells,
    SearchSection.parked,
    SearchSection.repos,
    SearchSection.files,
    SearchSection.actions,
  ];

  if (trimmed.isEmpty) {
    final groups = <SearchSectionGroup>[];
    if (recentIds.isNotEmpty) {
      final byId = {for (final e in catalog) e.id: e};
      final recents = [
        for (final id in recentIds)
          if (byId[id] case final entry?) RankedItem<SearchEntry>(item: entry, score: 0, indices: const []),
      ];
      if (recents.isNotEmpty) {
        groups.add(SearchSectionGroup(section: SearchSection.recent, items: recents));
      }
    }
    // Before a query: everything but the files, which a name finds (a repository's top folder is Browse's to list).
    for (final section in order.where((s) => s != SearchSection.files)) {
      final items = [
        for (final e in catalog)
          if (e.section == section) RankedItem<SearchEntry>(item: e, score: 0, indices: const []),
      ];
      if (items.isNotEmpty) {
        groups.add(SearchSectionGroup(section: section, items: items));
      }
    }
    return groups;
  }

  final ranked = rankItems<SearchEntry>(
    catalog,
    trimmed,
    title: (e) => e.title,
    sub: (e) => e.subtitle,
    keywords: (e) => e.keywords,
  );
  if (ranked.isEmpty) return const [];

  final bySection = <SearchSection, List<RankedItem<SearchEntry>>>{};
  for (final r in ranked) {
    bySection.putIfAbsent(r.item.section, () => []).add(r);
  }

  return [
    for (final section in order)
      if (bySection[section] case final list? when list.isNotEmpty) SearchSectionGroup(section: section, items: list),
  ];
}

/// Live grouped search results for the current box state, recents, and query.
final searchSectionsProvider = Provider.family<List<SearchSectionGroup>, ({AppLocalizations l10n, String query})>((
  ref,
  args,
) {
  final catalog = buildSearchEntries(
    sessions: ref.watch(sessionsProvider),
    home: ref.watch(sysopHomeProvider),
    hub: ref.watch(boxHubProvider),
    l10n: args.l10n,
    files: ref.watch(searchFilesProvider),
  );
  final recents = ref.watch(searchRecentsProvider);
  return groupSearchResults(catalog: catalog, recentIds: recents, query: args.query);
});
