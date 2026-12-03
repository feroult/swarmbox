import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/agent_card.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../application/sysop_home_provider.dart';
import '../application/unread_provider.dart';
import 'command_words.dart';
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
  late final List<AgentCard> _freshCatchUp;

  @override
  void initState() {
    super.initState();
    final unread = ref.read(unreadAgentIdsProvider);
    _freshCatchUp = [
      for (final a in ref.read(sysopHomeProvider)?.agents ?? const <AgentCard>[])
        if (unread.contains(a.agentId) && a.summary != null) a,
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_freshCatchUp.isNotEmpty) {
        ref.read(catchUpProvider.notifier).save(_freshCatchUp);
        final seen = ref.read(seenSummariesProvider.notifier);
        for (final a in _freshCatchUp) {
          seen.markSeen(a.agentId, a.summary!.at);
        }
      }
    });
  }

  Future<void> _confirmReset(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) {
        final c = SbColors.of(dialog);
        return AlertDialog(
          key: const Key('sysop-reset-dialog'),
          backgroundColor: c.surfaceRaised,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(
            'New Sysop conversation?',
            style: SbTheme.sans(fontSize: 17, fontWeight: FontWeight.w600, color: c.text),
          ),
          content: Text(
            'Starts a fresh Sysop session. Running agents stay open.',
            style: SbTheme.sans(fontSize: 14, color: c.textMuted),
          ),
          actions: [
            TextButton(
              key: const Key('sysop-reset-cancel'),
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(dialog.l10n.cancel),
            ),
            FilledButton(
              key: const Key('sysop-reset-confirm'),
              onPressed: () => Navigator.of(dialog).pop(true),
              child: const Text('New conversation'),
            ),
          ],
        );
      },
    );
    if (sure != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(sysopCommandsProvider).resetSysop();
      ref.read(catchUpProvider.notifier).clear();
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Started new Sysop conversation'), duration: Duration(seconds: 2)));
    } on CommandFailure catch (f) {
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(sysopHomeProvider);
    // No box (not paired yet, or still reaching it): what Home shows then (Connect, Reaching), never an empty chat.
    if (home == null) return const SysopScreen();
    final sessions = ref.watch(sessionsProvider);
    final persistedCatchUp = ref.watch(catchUpProvider);
    final briefing = ref.watch(briefingCatchUpProvider);
    final catchUp = _freshCatchUp.isNotEmpty ? _freshCatchUp : persistedCatchUp;
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final repoCount = sessions?.groups.length ?? 0;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              key: const Key('sysop-chat-header'),
              behavior: HitTestBehavior.opaque,
              onLongPress: () => _confirmReset(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.separator)),
                  ),
                  child: Row(
                    children: [
                      const BackToSysop(),
                      const SbSpriteWell(sprite: 'sysop', size: 32, spriteSize: 16),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.turnSysop,
                              key: const Key('sysop-chat-title'),
                              style: SbTheme.sans(
                                fontSize: 15.5,
                                height: 20 / 15.5,
                                fontWeight: FontWeight.w700,
                                color: c.text,
                              ),
                            ),
                            Text(
                              l10n.sysopChatSub(home.boxName, repoCount, home.agents.length),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SbTheme.mono(fontSize: 10.5, height: 15 / 10.5, color: c.textDim),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        key: const Key('sysop-reset-button'),
                        tooltip: l10n.newConversationTooltip,
                        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          backgroundColor: c.surfaceRaised,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(color: c.separator),
                          ),
                        ),
                        onPressed: () => _confirmReset(context),
                        icon: SbIcon('refresh-sm', size: 15, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Conversation(home: home, catchUp: catchUp, briefing: briefing),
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
