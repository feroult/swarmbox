import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/agent_card.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../application/sysop_home_provider.dart';
import '../application/unread_provider.dart';
import 'conversation.dart';
import 'sysop_dock.dart';
import 'sysop_screen.dart';

/// Full-screen multi-agent Sysop conversation: no banner wasting vertical space; the animated cube appears only when
/// the conversation is empty.
class SysopChatScreen extends ConsumerStatefulWidget {
  const SysopChatScreen({super.key});

  @override
  ConsumerState<SysopChatScreen> createState() => _SysopChatScreenState();
}

class _SysopChatScreenState extends ConsumerState<SysopChatScreen> {
  /// The agents with an unseen summary when the chat opened: its catch-up. Seen from then on (Home's "new" goes).
  late final List<AgentCard> _catchUp;

  @override
  void initState() {
    super.initState();
    final unread = ref.read(unreadAgentIdsProvider);
    _catchUp = [
      for (final a in ref.read(sysopHomeProvider)?.agents ?? const <AgentCard>[])
        if (unread.contains(a.agentId) && a.summary != null) a,
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final seen = ref.read(seenSummariesProvider.notifier);
      for (final a in _catchUp) {
        seen.markSeen(a.agentId, a.summary!.at);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(sysopHomeProvider);
    // No box (not paired yet, or still reaching it): what Home shows then (Connect, Reaching), never an empty chat.
    if (home == null) return const SysopScreen();
    final sessions = ref.watch(sessionsProvider);
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final repoCount = sessions?.groups.length ?? 0;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(6, 4, 12, 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.separator)),
              ),
              child: Row(
                children: [
                  const BackToSysop(),
                  const SbSpriteWell(sprite: 'sysop', size: 30, spriteSize: 16),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.turnSysop,
                          key: const Key('sysop-chat-title'),
                          style: SbTheme.sans(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.text),
                        ),
                        Text(
                          l10n.sysopChatSub(home.boxName, repoCount, home.agents.length),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Conversation(home: home, catchUp: _catchUp),
            ),
            SysopDock(
              placeholder: home.goalLive ? l10n.dockSteer : l10n.sysopCoordinateHint,
              targetPlaceholder: home.goalLive ? l10n.dockSteer : l10n.dockTellTarget,
              target: home.pointed,
              onClearTarget: () => ref.read(pointedAgentProvider.notifier).clear(),
              showStop: home.goalLive,
              speakWithLabel: !home.goalLive,
            ),
          ],
        ),
      ),
    );
  }
}
