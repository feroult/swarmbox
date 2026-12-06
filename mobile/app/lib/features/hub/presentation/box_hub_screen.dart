import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../admin/application/admin_provider.dart';
import '../../admin/presentation/admin_hub_group.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../common/presentation/stale_banner.dart';
import '../../connection/domain/connection_info.dart';
import '../../connection/presentation/health_words.dart';
import '../application/box_hub_provider.dart';

/// The Box hub (a tap on home's head): one grouped list, as a phone's own settings root is, of what the box has —
/// its connection, its previews (how many answer now), its usage (today's spend), its files — and Settings. A row the
/// box does not serve, or whose screen this app does not have yet, is not shown. Pull down to read it again.
class BoxHubScreen extends ConsumerWidget {
  const BoxHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final hub = ref.watch(boxHubProvider);
    final router = GoRouter.of(context);
    bool served(String path) => router.configuration.findMatch(Uri.parse(path)).isNotEmpty;

    final previews = hub.previews && served(Routes.previews);
    final usage = hub.usage && served(Routes.usage);
    final files = hub.files && served(Routes.filesBrowse);
    final live = previews ? ref.watch(livePreviewCountProvider).value : null;
    final spend = usage ? ref.watch(todaySpendProvider).value : null;
    final tag = Localizations.localeOf(context).toLanguageTag();

    return ScreenFrame(
      title: hub.boxName ?? l10n.hubTitle,
      child: RefreshIndicator.adaptive(
        onRefresh: () async {
          ref.invalidate(livePreviewCountProvider);
          ref.invalidate(todaySpendProvider);
          refreshAdmin(ref);
          if (usage) await ref.read(todaySpendProvider.future).catchError((Object _) => null);
        },
        child: ListView(
          key: const Key('box-hub'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            const StaleBanner(top: 0), // lost: these values are the box's last word (M59)
            SetGroup(
              children: [
                SetRow(
                  key: const Key('hub-connection'),
                  label: l10n.settingsConnection,
                  leading: _Tile(Icons.sensors_rounded, _healthColor(c, hub.health)),
                  value: healthWord(context, hub.health),
                  onTap: () => context.push(Routes.connection),
                ),
              ],
            ),
            if (previews || usage || files) ...[
              SetHead(l10n.hubOnTheBox),
              SetGroup(
                children: [
                  if (previews)
                    SetRow(
                      key: const Key('hub-previews'),
                      label: l10n.hubPreviews,
                      semanticsLabel: live == null ? null : '${l10n.hubPreviews}, ${l10n.previewsCount(live)}',
                      leading: _Tile(Icons.web_rounded, c.accent),
                      trailing: live == null || live == 0 ? null : _Badge(l10n.previewsCount(live)),
                      onTap: () => context.push(Routes.previews),
                    ),
                  if (usage)
                    SetRow(
                      key: const Key('hub-usage'),
                      label: l10n.hubUsage,
                      leading: _Tile(Icons.insights_rounded, c.success),
                      value: spend == null ? null : l10n.hubUsageToday(_dollars(tag).format(spend)),
                      onTap: () => context.push(Routes.usage),
                    ),
                  if (files)
                    SetRow(
                      key: const Key('hub-files'),
                      label: l10n.hubFiles,
                      leading: _Tile(Icons.folder_rounded, c.warning),
                      onTap: () => context.push(Routes.filesBrowse),
                    ),
                ],
              ),
            ],
            AdminHubGroup(served: served),
            const SizedBox(height: 20),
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
        ),
      ),
    );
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
