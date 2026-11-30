import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../connection/domain/connection_info.dart';
import '../domain/sysop_home.dart';

/// Screen 04's head (design.css `.head`): the sysop's sprite, SYSOP, the box and what waits, the bell to Activity.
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
    // 56 high as the design's .head, and taller when the text is larger (Dynamic Type), never cut.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        child: Row(
          children: [
            const SbSprite('sysop'),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.sysopWord, // .word: mono 12 · 700 · +0.1em
                    style: SbTheme.mono(
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w700,
                      color: c.text,
                    ).copyWith(letterSpacing: 1.2),
                  ),
                  const SizedBox(height: 2),
                  Semantics(
                    button: true,
                    hint: l10n.connectionOpen,
                    child: GestureDetector(
                      key: const Key('head-link'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => context.push(Routes.connection),
                      child: Text.rich(
                        TextSpan(
                          style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim), // .sub
                          children: [
                            TextSpan(text: home.boxName),
                            if (home.mark != SourceMark.none) ...[
                              TextSpan(
                                text: ' · ',
                                style: TextStyle(color: c.textDim.withValues(alpha: 0.6)),
                              ),
                              TextSpan(
                                text: home.mark == SourceMark.demo ? l10n.demoBadge : l10n.readOnlyBadge,
                                style: TextStyle(color: c.accent, fontWeight: FontWeight.w700),
                              ),
                            ],
                            if (_linkWord(context) case (final word, final color)) ...[
                              TextSpan(
                                text: ' · ',
                                style: TextStyle(color: c.textDim.withValues(alpha: 0.6)),
                              ),
                              TextSpan(
                                text: word,
                                style: TextStyle(color: color),
                              ),
                            ],
                            if (home.allowPending) ...[
                              TextSpan(
                                text: ' · ',
                                style: TextStyle(color: c.textDim.withValues(alpha: 0.6)),
                              ),
                              TextSpan(
                                text: l10n.sysopAllowAsk,
                                style: TextStyle(color: c.attention),
                              ),
                            ],
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox.square(
              dimension: 36, // .icon-btn
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IconButton(
                      key: const Key('to-activity'),
                      tooltip: l10n.activityButton,
                      padding: EdgeInsets.zero,
                      onPressed: () => context.push(Routes.activity),
                      icon: SbIcon('bell', color: c.textMuted),
                    ),
                  ),
                  if (home.needsYou)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IgnorePointer(
                        child: Container(
                          key: const Key('needs-you'),
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(color: c.attention, shape: BoxShape.circle),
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
