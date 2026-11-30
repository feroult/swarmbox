import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../pairing/presentation/connect_screen.dart';
import '../application/sysop_home_provider.dart';
import 'agent_rail.dart';
import 'conversation.dart';
import 'sysop_head.dart';

/// 04 · the sysop: home (design.css screen 04). Its head, the agents' rail, the conversation, the dock. Without a
/// box, Connect (01); with a box that has not answered yet, its name.
class SysopScreen extends ConsumerWidget {
  const SysopScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(sysopHomeProvider);
    if (home == null) {
      return switch (ref.watch(sysopStartProvider)) {
        SysopStart.noBox => const ConnectScreen(home: true),
        SysopStart.loading => const Scaffold(),
        SysopStart.reaching => _Reaching(name: ref.watch(linkedBoxNameProvider) ?? ''),
      };
    }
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

/// A box linked, its first state on its way: its name and a quiet line.
class _Reaching extends StatelessWidget {
  const _Reaching({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SbSprite('sysop', size: 48),
            const SizedBox(height: 16),
            Text(
              context.l10n.reachingBox(name), // prose: sans 14/21, muted
              key: const Key('reaching'),
              style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
