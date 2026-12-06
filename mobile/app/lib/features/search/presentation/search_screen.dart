import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../agents/presentation/agent_words.dart';
import '../../common/presentation/set_list.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/application/unread_provider.dart';
import '../../sysop/presentation/command_words.dart';
import '../../sysop/presentation/new_session_sheet.dart';
import '../application/search_provider.dart';
import '../domain/palette_match.dart';
import '../domain/search_entry.dart';

/// Native search screen pushed from Home's pull-down (iOS) or collapsing-head (Android) search field.
///
/// Shows recent selections before any query is typed, and live fuzzy-matched results grouped into sections (agents,
/// shells, parked, repositories, actions) using the Studio's bilingual matcher (`palette_match.dart`).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _controller;
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery)
      ..selection = TextSelection.collapsed(offset: widget.initialQuery.length);
  }

  @override
  void didUpdateWidget(covariant SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != oldWidget.initialQuery && widget.initialQuery != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.initialQuery,
        selection: TextSelection.collapsed(offset: widget.initialQuery.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.sysop);
    }
  }

  Future<void> _activate(SearchEntry entry) async {
    ref.read(hapticsProvider).selection();
    ref.read(searchRecentsProvider.notifier).record(entry.id);
    switch (entry.target) {
      case AgentSearchTarget(:final agent):
        ref.read(seenSummariesProvider.notifier).markSeen(agent.agentId, agent.summary?.at);
        if (mounted) context.pushReplacement(Routes.lens(agent.agentId));
      case ShellSearchTarget(:final shell):
        if (mounted) context.pushReplacement(Routes.terminal(shell.agentId));
      case ParkedSearchTarget(:final parked):
        await _wakeParked(parked.pinId, parked.title);
      case RepoNewAgentTarget(:final group):
        if (!mounted) return;
        await showNewSessionSheet(context, initialRepo: group.name);
      case ActionSearchTarget(:final action):
        await _runAction(action);
    }
  }

  Future<void> _wakeParked(String pinId, String title) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(sysopCommandsProvider).wakeParked(pinId);
      if (!mounted) return;
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.wokeParked(title)), duration: const Duration(seconds: 2)));
      _close();
    } on CommandFailure catch (f) {
      if (!mounted) return;
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
    }
  }

  Future<void> _runAction(SearchActionId action) async {
    switch (action) {
      case SearchActionId.newSession:
        if (!mounted) return;
        await showNewSessionSheet(context);
      case SearchActionId.previews:
        if (mounted) context.pushReplacement(Routes.previews);
      case SearchActionId.usage:
        if (mounted) context.pushReplacement(Routes.usage);
      case SearchActionId.newConversation:
        final sure = await showConfirm(
          context,
          key: const Key('search-reset-sysop-dialog'),
          title: context.l10n.sysopResetTitle,
          body: context.l10n.sysopResetBody,
          confirmLabel: context.l10n.sysopResetConfirm,
          destructive: true,
        );
        if (!sure || !mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        try {
          await ref.read(sysopCommandsProvider).resetSysop();
          if (!mounted) return;
          messenger
            ?..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(context.l10n.sysopResetDone), duration: const Duration(seconds: 2)));
          _close();
        } on CommandFailure catch (f) {
          if (!mounted) return;
          messenger
            ?..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
        }
      case SearchActionId.stopSysop:
        final messenger = ScaffoldMessenger.maybeOf(context);
        try {
          await ref.read(sysopCommandsProvider).stop();
          if (!mounted) return;
          _close();
        } on CommandFailure catch (f) {
          if (!mounted) return;
          messenger
            ?..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final query = _controller.text;
    final groups = ref.watch(searchSectionsProvider((l10n: l10n, query: query)));

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: Scaffold(
        backgroundColor: c.background,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SearchHeader(
                controller: _controller,
                focusNode: _focusNode,
                onChanged: (_) => setState(() {}),
                onClear: () {
                  _controller.clear();
                  setState(() {});
                  _focusNode.requestFocus();
                },
                onClose: _close,
              ),
              Expanded(
                child: groups.isEmpty
                    ? _EmptyResults(query: query.trim())
                    : ListView.builder(
                        key: const Key('search-results'),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.only(top: 4, bottom: 28),
                        itemCount: groups.length,
                        itemBuilder: (context, index) {
                          final group = groups[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SetHead(_sectionLabel(context, group.section)),
                              SetGroup(
                                children: [
                                  for (final ranked in group.items)
                                    _SearchResultRow(ranked: ranked, onTap: () => unawaited(_activate(ranked.item))),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _sectionLabel(BuildContext context, SearchSection section) {
    final l10n = context.l10n;
    return switch (section) {
      SearchSection.recent => l10n.searchSectionRecent,
      SearchSection.agents => l10n.searchSectionAgents,
      SearchSection.shells => l10n.searchSectionShells,
      SearchSection.parked => l10n.searchSectionParked,
      SearchSection.repos => l10n.searchSectionRepos,
      SearchSection.actions => l10n.searchSectionActions,
    };
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
    required this.onClose,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final cupertino = isCupertino(context);
    final hasText = controller.text.isNotEmpty;

    if (cupertino) {
      // iOS idiom: rounded search field + Cancel button on the right.
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 38,
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.separator),
                ),
                alignment: Alignment.center,
                child: TextField(
                  key: const Key('search-input'),
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: onChanged,
                  style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.text),
                  cursorColor: c.accent,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(left: 10, right: 6),
                      child: Icon(Icons.search_rounded, size: 19, color: c.textMuted),
                    ),
                    prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    suffixIcon: hasText
                        ? IconButton(
                            key: const Key('search-clear'),
                            tooltip: l10n.searchClear,
                            onPressed: onClear,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                            icon: Icon(Icons.cancel_rounded, size: 18, color: c.textDim),
                          )
                        : null,
                    hintText: l10n.searchPlaceholder,
                    hintStyle: SbTheme.sans(fontSize: 14.5, height: 20 / 14.5, color: c.textDim),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            TextButton(
              key: const Key('search-cancel'),
              onPressed: onClose,
              style: TextButton.styleFrom(
                foregroundColor: c.accent,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: Text(
                l10n.searchCancel,
                style: SbTheme.sans(fontSize: 15.5, fontWeight: FontWeight.w500, color: c.accent),
              ),
            ),
          ],
        ),
      );
    }

    // Android Material 3 idiom: full-width search bar with Back arrow on the left and hairline divider below.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.background,
        border: Border(bottom: BorderSide(color: c.separator)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Row(
          children: [
            IconButton(
              key: const Key('search-back'),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: onClose,
              icon: Icon(Icons.arrow_back_rounded, size: 22, color: c.text),
            ),
            Expanded(
              child: TextField(
                key: const Key('search-input'),
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: onChanged,
                style: SbTheme.sans(fontSize: 16, height: 22 / 16, color: c.text),
                cursorColor: c.accent,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                  hintText: l10n.searchPlaceholder,
                  hintStyle: SbTheme.sans(fontSize: 15.5, height: 22 / 15.5, color: c.textDim),
                ),
              ),
            ),
            if (hasText)
              IconButton(
                key: const Key('search-clear'),
                tooltip: l10n.searchClear,
                onPressed: onClear,
                icon: Icon(Icons.close_rounded, size: 20, color: c.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({required this.ranked, required this.onTap});

  final RankedItem<SearchEntry> ranked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final entry = ranked.item;
    final titleColor = entry.isDestructive ? c.danger : c.text;

    return InkWell(
      key: Key('search-item-${entry.id}'),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              _Leading(entry: entry),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HighlightedTitle(
                      text: entry.title,
                      indices: ranked.indices,
                      baseColor: titleColor,
                      highlightColor: entry.isDestructive ? c.danger : c.accent,
                    ),
                    if (entry.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        entry.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SbTheme.sans(fontSize: 12.5, height: 17 / 12.5, color: c.textDim),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 18, color: c.textDim),
            ],
          ),
        ),
      ),
    );
  }
}

class _Leading extends StatelessWidget {
  const _Leading({required this.entry});

  final SearchEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return switch (entry.target) {
      AgentSearchTarget(:final agent) => SbSpriteWell(sprite: agent.sprite, size: 32, dot: agent.dot),
      ShellSearchTarget(:final shell) => SbSpriteWell(sprite: shell.sprite, size: 32),
      ParkedSearchTarget(:final parked) => SbSpriteWell(sprite: parked.sprite, size: 32),
      RepoNewAgentTarget() => _IconTile(Icons.add_circle_outline_rounded, c.accent),
      ActionSearchTarget(:final action) => switch (action) {
        SearchActionId.newSession => _IconTile(Icons.add_rounded, c.accent),
        SearchActionId.previews => _IconTile(Icons.web_rounded, c.accent),
        SearchActionId.usage => _IconTile(Icons.insights_rounded, c.success),
        SearchActionId.newConversation => _IconTile(Icons.refresh_rounded, c.warning),
        SearchActionId.stopSysop => _IconTile(Icons.stop_circle_outlined, c.danger),
      },
    };
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile(this.icon, this.color);

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
      child: Icon(icon, size: 18, color: color),
    ),
  );
}

class _HighlightedTitle extends StatelessWidget {
  const _HighlightedTitle({
    required this.text,
    required this.indices,
    required this.baseColor,
    required this.highlightColor,
  });

  final String text;
  final List<int> indices;
  final Color baseColor;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    final baseStyle = SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: baseColor);
    if (indices.isEmpty) {
      return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: baseStyle);
    }
    final hitSet = indices.toSet();
    final spans = <TextSpan>[];
    var runStart = 0;
    var inHit = hitSet.contains(0);
    for (var i = 1; i <= text.length; i++) {
      final nowHit = i < text.length && hitSet.contains(i);
      if (i == text.length || nowHit != inHit) {
        spans.add(
          TextSpan(
            text: text.substring(runStart, i),
            style: inHit ? baseStyle.copyWith(color: highlightColor, fontWeight: FontWeight.w700) : baseStyle,
          ),
        );
        runStart = i;
        inHit = nowHit;
      }
    }
    return Text.rich(TextSpan(children: spans), maxLines: 1, overflow: TextOverflow.ellipsis);
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Center(
      key: const Key('search-empty'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded, size: 36, color: c.textDim),
            const SizedBox(height: 12),
            Text(
              l10n.searchNoResults(query),
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 15.5, fontWeight: FontWeight.w600, color: c.text),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.searchNoResultsHint,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
