import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../pairing/presentation/connect_screen.dart';
import '../application/sysop_home_provider.dart';
import 'agent_rail.dart';
import 'conversation.dart';
import 'sysop_dock.dart';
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
            SysopDock(
              placeholder: home.goalLive ? l10n.dockSteer : l10n.dockTell,
              targetPlaceholder: home.goalLive ? l10n.dockSteer : l10n.dockTellTarget,
              target: pointed,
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

/// A box linked, its first state on its way: the cube assembling, and its name.
class _Reaching extends StatelessWidget {
  const _Reaching({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SbSwarmCube(size: 160),
                const SizedBox(height: 24),
                Text(
                  context.l10n.reachingBox(name), // mono 12.5/19, muted: a state, said once
                  key: const Key('reaching'),
                  textAlign: TextAlign.center,
                  style: SbTheme.mono(fontSize: 12.5, height: 19 / 12.5, color: c.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
