import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../core/platform/adaptive.dart';
import '../../agents/application/sessions_provider.dart';
import '../../agents/domain/agent_card.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../sysop_activity/application/sysop_activity_provider.dart';
import '../../sysop_activity/presentation/sysop_activity_view.dart';
import '../application/refresh.dart';
import '../application/sysop_home_provider.dart';
import '../application/unread_provider.dart';
import 'command_words.dart';
import 'conversation.dart';
import 'sysop_dock.dart';
import 'sysop_screen.dart';

/// Full-screen multi-agent Sysop conversation: no banner wasting vertical space; the animated cube appears only when
/// the conversation is empty.
///
/// Where the box serves the sysop's activity (m-v1 1.14), a segmented control under the header switches between the
/// conversation and the Activity view ([SysopActivityView]); [activity] opens on it (`/sysop?view=activity`).
class SysopChatScreen extends ConsumerStatefulWidget {
  const SysopChatScreen({super.key, this.activity = false});

  /// Opens on the Activity view.
  final bool activity;

  @override
  ConsumerState<SysopChatScreen> createState() => _SysopChatScreenState();
}

class _SysopChatScreenState extends ConsumerState<SysopChatScreen> {
  /// The agents with an unseen summary when the chat opened: its catch-up. Seen from then on (Home's "new" goes).
  late final List<AgentCard> _freshCatchUp;

  /// The Activity view is showing (else the conversation).
  late bool _activity = widget.activity;

  @override
  void didUpdateWidget(SysopChatScreen old) {
    super.didUpdateWidget(old);
    // A link to the other view while this screen shows (`/sysop` ⇄ `/sysop?view=activity`) switches to it.
    if (widget.activity != old.activity) _activity = widget.activity;
  }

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
    final sure = await showConfirm(
      context,
      key: const Key('sysop-reset-dialog'),
      title: context.l10n.sysopResetTitle,
      body: context.l10n.sysopResetBody,
      confirmLabel: context.l10n.sysopResetConfirm,
      destructive: true,
      confirmKey: const Key('sysop-reset-confirm'),
      cancelKey: const Key('sysop-reset-cancel'),
    );
    if (!sure || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(sysopCommandsProvider).resetSysop();
      ref.read(catchUpProvider.notifier).clear();
      if (!context.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.sysopResetDone), duration: const Duration(seconds: 2)));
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
    final served = ref.watch(sysopActivityServedProvider);
    final activity = served && _activity;

    return Scaffold(
      body: AdaptiveSafeArea(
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
                      // Less frequent actions in the platform's menu (an iOS pull-down, the Android overflow);
                      // there is no refresh button: the feed is live, and a pull down reads the box afresh.
                      AdaptiveMenuButton(
                        buttonKey: const Key('sysop-chat-menu'),
                        identifier: 'sysop-chat.more',
                        label: l10n.sysopChatMenu,
                        items: [
                          SbMenuItem(
                            key: const Key('sysop-reset-button'),
                            label: l10n.newConversationTooltip,
                            icon: 'plus',
                            onSelected: () => _confirmReset(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (served)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: SbSegmented<bool>(
                  key: const Key('sysop-chat-view'),
                  options: [(false, l10n.sysopActSegConversation), (true, l10n.sysopActSegActivity)],
                  selected: activity,
                  onHaptic: (k) => ref.read(hapticsProvider).play(k),
                  onChanged: (v) => setState(() => _activity = v),
                ),
              ),
            if (activity)
              Expanded(
                child: Semantics(
                  container: true,
                  identifier: 'sysop-activity',
                  explicitChildNodes: true,
                  child: const SysopActivityView(),
                ),
              )
            else ...[
              Expanded(
                // Pull down: the link tries again now and reads the box afresh (§0.5: pull to refresh, with a haptic).
                child: RefreshIndicator.adaptive(
                  key: const Key('sysop-chat-refresh'),
                  onRefresh: () {
                    ref.read(hapticsProvider).medium();
                    return ref.read(homeRefreshProvider)();
                  },
                  color: c.accent,
                  child: Conversation(home: home, catchUp: catchUp, briefing: briefing),
                ),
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
          ],
        ),
      ),
    );
  }
}
