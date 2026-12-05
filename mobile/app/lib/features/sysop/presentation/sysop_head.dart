import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../connection/domain/connection_info.dart';
import '../domain/sysop_home.dart';
import 'inbox_sheet.dart';
import 'new_session_sheet.dart';

/// Home's header: SwarmBox cube, box name + live summary line (taps open Connection diagnostics), quiet Inbox pill,
/// `+` New session button, and Settings gear.
class SysopHead extends StatelessWidget {
  const SysopHead({super.key, required this.home, this.shellCount = 0});

  final SysopHome home;
  final int shellCount;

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
    final count = home.needsYouCount;
    final linkWord = _linkWord(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        // The buttons' 48 px tap targets take the padding they once had: the head and its icons stay where they were.
        padding: const EdgeInsets.fromLTRB(16, 2, 10, 2),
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
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.centerLeft,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          home.boxName,
                          key: const Key('head-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.sans(
                            fontSize: 17,
                            height: 21 / 17,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ).copyWith(letterSpacing: -0.3),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: linkWord != null ? linkWord.$2 : c.success,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  style: SbTheme.sans(fontSize: 11.5, height: 15 / 11.5, color: c.textDim),
                                  children: [
                                    if (linkWord != null)
                                      TextSpan(
                                        text: linkWord.$1,
                                        style: TextStyle(color: linkWord.$2, fontWeight: FontWeight.w500),
                                      )
                                    else
                                      TextSpan(text: l10n.homeSubCount(home.agents.length, home.busy, shellCount)),
                                    if (home.mark != SourceMark.none) ...[
                                      const TextSpan(text: ' · '),
                                      TextSpan(
                                        text: home.mark == SourceMark.demo ? l10n.demoBadge : l10n.readOnlyBadge,
                                        style: SbTheme.mono(fontSize: 10, fontWeight: FontWeight.w700, color: c.accent),
                                      ),
                                    ],
                                  ],
                                ),
                                key: const Key('head-sub'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Quiet Inbox pill: muted when clear, amber with count when items need you. Its tap target is 48 × 48, the
            // pill inside it as drawn.
            InkWell(
              key: const Key('to-inbox'),
              customBorder: const StadiumBorder(),
              onTap: () => showInboxSheet(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: count > 0 ? c.warning.withValues(alpha: 0.14) : c.surfaceRaised,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: count > 0 ? c.warning.withValues(alpha: 0.36) : c.separator),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (count > 0) ...[
                          const SbStateDot(SbDot.blocked),
                          const SizedBox(width: 5),
                          Text(
                            '$count',
                            key: const Key('needs-you'),
                            style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w700, color: c.warning),
                          ),
                        ] else
                          Text(
                            l10n.inboxTitle,
                            style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w500, color: c.textDim),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            IconButton(
              key: const Key('to-new-session'),
              tooltip: l10n.newSessionTitle,
              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                backgroundColor: c.accentBg,
                foregroundColor: c.accent,
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              onPressed: () => showNewSessionSheet(context),
              icon: SbIcon('plus', size: 17, color: c.accent),
            ),
            const SizedBox(width: 4),
            IconButton(
              key: const Key('to-settings'),
              tooltip: l10n.settingsTitle,
              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded),
              onPressed: () => context.push(Routes.settings),
              icon: SbIcon('gear', size: 17, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
