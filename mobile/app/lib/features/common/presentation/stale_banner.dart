import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../sysop/application/link_banner_provider.dart';
import '../../sysop/domain/link_banner.dart';
import '../application/stale_provider.dart';
import 'two_pane.dart';

/// The one sign, under a screen's head, that the box is lost and what the screen shows is its last word (mobile plan
/// M59): since when, Retry (the link tries again now) and Details (Connection); after 10 s, what to check. Back, a green
/// "Back online" for 2 s and a short success haptic. A screen reader hears the loss once and the return once, however
/// many banners are on screen. Nothing while the box is followed live.
class StaleBanner extends ConsumerStatefulWidget {
  const StaleBanner({super.key, this.showSince = true, this.top = 8});

  /// Whether the banner says since when; home's head already does.
  final bool showSince;

  /// The room above it, from the head (home's head is airy already).
  final double top;

  @override
  ConsumerState<StaleBanner> createState() => _StaleBannerState();
}

class _StaleBannerState extends ConsumerState<StaleBanner> {
  @override
  void initState() {
    super.initState();
    // Lost already when the screen opens (the app started without the box): said once too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _changed(ref.read(linkBannerProvider));
    });
  }

  void _changed(LinkBanner next) {
    if (!ref.read(staleSpokenProvider.notifier).claim(next)) return;
    final l10n = context.l10n;
    if (next == LinkBanner.back) ref.read(hapticsProvider).notify();
    final words = next == LinkBanner.back ? l10n.homeStateBack : l10n.staleLost;
    unawaited(SemanticsService.sendAnnouncement(View.of(context), words, Directionality.of(context)));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<LinkBanner>(linkBannerProvider, (_, next) => _changed(next));
    final banner = ref.watch(linkBannerProvider);
    final stale = ref.watch(staleProvider);
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final still = MediaQuery.disableAnimationsOf(context);
    final since = stale?.lastLive;
    final Widget content = switch (banner) {
      LinkBanner.none => const SizedBox(width: double.infinity),
      LinkBanner.back => _Bar(
        key: const Key('link-banner-back'),
        top: widget.top,
        tone: c.success,
        icon: Icons.check_circle_rounded,
        text: l10n.homeStateBack,
      ),
      LinkBanner.lost || LinkBanner.stuck => _Bar(
        key: Key('link-banner-${banner.name}'),
        top: widget.top,
        tone: c.warning,
        icon: Icons.cloud_off_rounded,
        text: !widget.showSince
            ? l10n.staleShowing
            : since == null
            ? l10n.homeStateOffline
            : l10n.homeStateOfflineSince(since),
        hint: banner == LinkBanner.stuck ? l10n.homeStateStuck : null,
        actions: [
          TextButton(
            key: const Key('link-retry'),
            onPressed: () {
              ref.read(hapticsProvider).light();
              unawaited(ref.read(linkBannerProvider.notifier).retry());
            },
            style: _actionStyle(c),
            child: Text(l10n.homeStateRetry),
          ),
          TextButton(
            key: const Key('link-details'),
            onPressed: () => openDetail(context, Routes.connection),
            style: _actionStyle(c),
            child: Text(l10n.staleDetails),
          ),
        ],
      ),
    };
    // Each change is announced once, above (not a live region: every banner on screen would speak it).
    final shown = Semantics(container: true, child: content);
    if (still) return shown;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: shown,
    );
  }

  ButtonStyle _actionStyle(SbColors c) => TextButton.styleFrom(
    minimumSize: const Size(64, 48),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    foregroundColor: c.warning,
    textStyle: SbTheme.sans(fontSize: 13, fontWeight: FontWeight.w700),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({
    super.key,
    required this.top,
    required this.tone,
    required this.icon,
    required this.text,
    this.hint,
    this.actions,
  });

  final double top;
  final Color tone;
  final IconData icon;
  final String text;
  final String? hint;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, top, 16, 8),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        alignment: AlignmentDirectional.centerStart, // one line ("Back online") sits in the middle
        padding: EdgeInsets.fromLTRB(12, 8, 12, actions == null ? 8 : 0),
        decoration: BoxDecoration(
          color: Color.alphaBlend(tone.withValues(alpha: 0.12), c.background),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tone.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(icon, size: 16, color: tone),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        text,
                        style: SbTheme.sans(
                          fontSize: 12.5,
                          height: 17 / 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                        ),
                      ),
                      if (hint != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          hint!,
                          style: SbTheme.sans(fontSize: 11.5, height: 16 / 11.5, color: c.textMuted),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (actions case final actions?)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(children: actions),
              ),
          ],
        ),
      ),
    );
  }
}
