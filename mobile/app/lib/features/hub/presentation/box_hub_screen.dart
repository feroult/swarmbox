import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../admin/application/admin_provider.dart';
import '../../admin/presentation/admin_hub_group.dart';
import '../../common/presentation/large_title_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../common/presentation/stale_banner.dart';
import '../../connection/domain/connection_info.dart';
import '../../connection/presentation/health_words.dart';
import '../../settings/application/box_settings.dart';
import '../../settings/presentation/box_section.dart';
import '../../worktrees/application/worktree_provider.dart';
import '../application/box_hub_provider.dart';
import 'hub_header.dart';

/// The Box hub (a tap on home's head): the box's own page, as a phone's settings have one for a device. Its header
/// (the mark, the name, the state in words, the release), then what is on the box (Previews with how many answer now,
/// Usage with today's spend, Files, Worktrees with how many there are), its administration (M56), its settings and
/// facts (M32's section), and the connection (state, address, API). The app's own Settings is the last row. A row the
/// box does not serve, or whose screen this app does not have, is not shown; one whose capability is not known yet
/// shows with a placeholder value. Pull down to read it again.
class BoxHubScreen extends ConsumerWidget {
  const BoxHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final hub = ref.watch(boxHubProvider);
    final router = GoRouter.of(context);
    bool served(String path) => router.configuration.findMatch(Uri.parse(path)).isNotEmpty;

    // A row shows unless the box is known not to serve it (M70): while its meta is on the way, the row is there with
    // a placeholder for its value, so nothing pops in later.
    final previews = !hub.previews.isAbsent && served(Routes.previews);
    final usage = !hub.usage.isAbsent && served(Routes.usage);
    final files = !hub.files.isAbsent && served(Routes.filesBrowse);
    final worktrees = ref.watch(worktreeScreenAvailableProvider)
        ? ref.watch(hubWorktreesProvider)
        : const <HubWorktree>[];
    final live = previews ? ref.watch(livePreviewCountProvider).value : null;
    final spend = usage ? ref.watch(todaySpendProvider).value : null;
    const pending = SbSkeleton(key: Key('hub-pending'), width: 56, height: 11);
    final tag = Localizations.localeOf(context).toLanguageTag();
    final address = hub.address ?? (hub.source == ConnectionSource.paired ? null : l10n.settingsInTheApp);

    return LargeTitleFrame(
      title: l10n.hubTitle,
      listKey: const Key('box-hub'),
      onRefresh: () async {
        ref.invalidate(livePreviewCountProvider);
        ref.invalidate(todaySpendProvider);
        ref.invalidate(boxSettingsProvider);
        refreshAdmin(ref);
        if (hub.usage.isPresent) await ref.read(todaySpendProvider.future).catchError((Object _) => null);
      },
      children: [
        const StaleBanner(top: 0), // lost: these values are the box's last word (M59)
        const HubHeader(),
        if (previews || usage || files || worktrees.isNotEmpty) ...[
          SetHead(l10n.hubOnTheBox, first: true),
          SetGroup(
            children: [
              if (previews)
                SetRow(
                  key: const Key('hub-previews'),
                  label: l10n.hubPreviews,
                  semanticsLabel: live == null ? null : '${l10n.hubPreviews}, ${l10n.previewsCount(live)}',
                  leading: _Tile(Icons.web_rounded, c.accent),
                  trailing: hub.previews.isUnknown
                      ? pending
                      : (live == null || live == 0 ? null : _Badge(l10n.previewsCount(live))),
                  trailingWords: !hub.previews.isUnknown,
                  onTap: () => context.push(Routes.previews),
                ),
              if (usage)
                SetRow(
                  key: const Key('hub-usage'),
                  label: l10n.hubUsage,
                  leading: _Tile(Icons.insights_rounded, c.success),
                  value: spend == null ? null : l10n.hubUsageToday(_dollars(tag).format(spend)),
                  trailing: hub.usage.isUnknown ? pending : null,
                  onTap: () => context.push(Routes.usage),
                ),
              if (files)
                SetRow(
                  key: const Key('hub-files'),
                  label: l10n.hubFiles,
                  leading: _Tile(Icons.folder_rounded, c.warning),
                  onTap: () => context.push(Routes.filesBrowse),
                ),
              if (worktrees.isNotEmpty)
                SetRow(
                  key: const Key('hub-worktrees'),
                  label: l10n.hubWorktrees,
                  leading: _Tile(Icons.account_tree_rounded, c.attention),
                  value: '${worktrees.length}',
                  semanticsLabel: '${l10n.hubWorktrees}, ${worktrees.length}',
                  onTap: () => unawaited(_pickWorktree(context, worktrees)),
                ),
            ],
          ),
        ],
        AdminHubGroup(served: served),
        const BoxSection(),
        SetHead(l10n.hubConnectionHead),
        SetGroup(
          children: [
            SetRow(
              key: const Key('hub-connection'),
              label: l10n.settingsConnection,
              leading: _Tile(Icons.sensors_rounded, _healthColor(c, hub.health)),
              value: healthWord(context, hub.health),
              onTap: () => context.push(Routes.connection),
            ),
            if (address != null) SetRow(key: const Key('hub-address'), label: l10n.settingsAddress, value: address),
            if (hub.apiVersion case final api?)
              SetRow(key: const Key('hub-api'), label: l10n.settingsApiVersion, value: api),
          ],
        ),
        const SizedBox(height: 28),
        SetGroup(
          children: [
            SetRow(
              key: const Key('hub-settings'),
              label: l10n.settingsTitle,
              leading: _Tile(Icons.settings_rounded, c.textMuted),
              onTap: () => context.push(Routes.settings),
            ),
          ],
        ),
      ],
    );
  }

  /// The worktrees to choose from, as the platform's action sheet; the chosen one's screen is pushed.
  static Future<void> _pickWorktree(BuildContext context, List<HubWorktree> worktrees) async {
    final l10n = context.l10n;
    final id = await showActionSheet<String>(
      context,
      title: l10n.hubWorktreesPick,
      actions: [
        for (final w in worktrees)
          SbAction(
            key: Key('hub-worktree-${w.worktreeId}'),
            label: l10n.hubWorktreeAction(w.repo, w.branch, w.base),
            value: w.worktreeId,
            icon: 'branch-sm',
          ),
      ],
    );
    if (id != null && context.mounted) unawaited(context.push(Routes.worktree(id)));
  }

  /// US dollars as the language writes them: `$19.76` in English, `US$ 19,76` in Portuguese (where `$` alone reads
  /// as any dollar, and R$ is the money at home).
  static NumberFormat _dollars(String tag) => tag.startsWith('en')
      ? NumberFormat.simpleCurrency(locale: tag, name: 'USD')
      : NumberFormat.currency(locale: tag, name: 'USD', symbol: r'US$');

  static Color _healthColor(SbColors c, ConnectionHealth? health) => switch (health) {
    ConnectionHealth.live => c.success,
    ConnectionHealth.connecting || null => c.textMuted,
    ConnectionHealth.reconnecting => c.warning,
    ConnectionHealth.needsLogin || ConnectionHealth.incompatible => c.danger,
  };
}

/// A row's icon on its tinted square, as a phone's settings list draws them.
class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.color);

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
      child: Icon(icon, size: 19, color: color),
    ),
  );
}

/// The live count on the Previews row: accent, on its pill.
class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      key: const Key('hub-previews-live'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(99)),
      child: Text(
        text,
        style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, fontWeight: FontWeight.w700, color: c.accent),
      ),
    );
  }
}
