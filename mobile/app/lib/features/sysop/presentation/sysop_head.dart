import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../connection/domain/connection_info.dart';
import '../domain/sysop_home.dart';

/// Screen 04's head (design.css `.head`): the SwarmBox cube, the box's name, what the sysop does and what waits;
/// Settings (the gear) and Activity (the bell, with how many things need you).
class SysopHead extends StatelessWidget {
  const SysopHead({super.key, required this.home});

  final SysopHome home;

  /// What the head says of the link when it is not live, and in which colour: the state on screen is the last one seen.
  (String, Color)? _linkWord(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return switch (home.link) {
      ConnectionHealth.live || ConnectionHealth.connecting => null,
      ConnectionHealth.reconnecting => (
        home.lastLive == null ? l10n.linkReconnecting : l10n.linkOfflineSince(home.lastLive!.toLocal()),
        c.warning,
      ),
      ConnectionHealth.needsLogin => (l10n.linkNeedsLogin, c.danger),
      ConnectionHealth.incompatible => (l10n.linkIncompatible, c.danger),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final dim = TextStyle(color: c.textDim.withValues(alpha: 0.6));
    final count = home.needsYouCount;
    // 56 high as the design's .head, and taller when the text is larger (Dynamic Type), never cut. The icons' buttons
    // are 44 square, their glyphs on the 16 pt gutter.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 2, 4),
        child: Row(
          children: [
            const SbCubeMark(size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                button: true,
                hint: l10n.connectionOpen,
                child: GestureDetector(
                  key: const Key('head-link'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => context.push(Routes.connection),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        home.boxName, // the box's name: mono 15/20 · 700, as every screen's title
                        key: const Key('head-title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SbTheme.mono(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w700, color: c.text),
                      ),
                      Text.rich(
                        TextSpan(
                          style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim), // .sub
                          children: [
                            TextSpan(
                              text: home.hasSysop ? l10n.headSysop(home.sysopActivity.name) : l10n.headNoSysop,
                              style: TextStyle(
                                color: home.sysopActivity == SysopActivity.working ? c.accentBright : c.textDim,
                              ),
                            ),
                            if (home.mark != SourceMark.none) ...[
                              TextSpan(text: ' · ', style: dim),
                              TextSpan(
                                text: home.mark == SourceMark.demo ? l10n.demoBadge : l10n.readOnlyBadge,
                                style: TextStyle(color: c.accent, fontWeight: FontWeight.w700),
                              ),
                            ],
                            if (_linkWord(context) case (final word, final color)) ...[
                              TextSpan(text: ' · ', style: dim),
                              TextSpan(
                                text: word,
                                style: TextStyle(color: color),
                              ),
                            ],
                            if (home.allowPending) ...[
                              TextSpan(text: ' · ', style: dim),
                              TextSpan(
                                text: l10n.sysopAllowAsk,
                                style: TextStyle(color: c.attention),
                              ),
                            ],
                          ],
                        ),
                        key: const Key('head-sub'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              key: const Key('to-settings'),
              tooltip: l10n.settingsTitle,
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              padding: EdgeInsets.zero,
              onPressed: () => context.push(Routes.settings),
              icon: SbIcon('gear', color: c.textMuted),
            ),
            SizedBox.square(
              dimension: 44,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: IconButton(
                      key: const Key('to-activity'),
                      tooltip: count == 0 ? l10n.activityButton : l10n.activityNeedsYouCount(count),
                      padding: EdgeInsets.zero,
                      onPressed: () => context.push(Routes.activity),
                      icon: SbIcon('bell', color: c.textMuted),
                    ),
                  ),
                  if (count > 0)
                    Positioned(
                      top: 8,
                      left: 24,
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: Container(
                            key: const Key('needs-you'),
                            constraints: const BoxConstraints(minWidth: 14),
                            height: 14,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: c.attention,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: c.background, width: 1.5),
                            ),
                            child: Text(
                              '$count', // mono 9 · 700 on peach: the count, not a word
                              textScaler: TextScaler.noScaling,
                              style: SbTheme.mono(
                                fontSize: 9,
                                height: 1,
                                fontWeight: FontWeight.w700,
                                color: c.background,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
