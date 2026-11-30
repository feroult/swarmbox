import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../hello/presentation/hello_screen.dart';
import '../application/sysop_home_provider.dart';
import 'agent_rail.dart';
import 'conversation.dart';
import 'sysop_head.dart';

/// 04 · the sysop: home (design.css screen 04). Its head, the agents' rail, the conversation, the dock. Without a
/// box yet, the hello screen (pairing, wave 3, will lead to Connect instead).
class SysopScreen extends ConsumerWidget {
  const SysopScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(sysopHomeProvider);
    if (home == null) return const HelloScreen();
    final l10n = context.l10n;
    final pointed = home.pointed;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SysopHead(home: home),
            AgentRail(home: home),
            Expanded(child: Conversation(home: home)),
            SbDock(
              placeholder: home.goalLive ? l10n.dockSteer : l10n.dockTell,
              target: pointed == null ? null : SbTarget(sprite: pointed.sprite, name: pointed.title),
              onClearTarget: () => ref.read(pointedAgentProvider.notifier).clear(),
              stopLabel: home.goalLive ? l10n.stop : null,
              speakLabel: l10n.speak,
              speakWithLabel: !home.goalLive,
            ),
          ],
        ),
      ),
    );
  }
}
