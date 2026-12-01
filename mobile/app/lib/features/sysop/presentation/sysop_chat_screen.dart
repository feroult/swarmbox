import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/application/sessions_provider.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../application/sysop_home_provider.dart';
import 'conversation.dart';
import 'sysop_dock.dart';

/// Full-screen multi-agent Sysop conversation: no banner wasting vertical space; the animated cube appears only when
/// the conversation is empty.
class SysopChatScreen extends ConsumerWidget {
  const SysopChatScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(sysopHomeProvider);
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
                        if (home != null)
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
            Expanded(child: home == null ? const SizedBox.shrink() : Conversation(home: home)),
            if (home != null)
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
