import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../agents/presentation/agent_actions.dart';
import '../../agents/presentation/agent_words.dart';
import '../domain/sysop_home.dart';

/// The agents' label and rail of screen 04 (design.css `.label`, `.rail`): a tap opens an agent's Lens, a long press
/// offers its quick actions (point the sysop at it first). The tiles are sized so the third always peeks in, a
/// deliberate cut that says the rail scrolls.
class AgentRail extends ConsumerWidget {
  const AgentRail({super.key, required this.home});

  final SysopHome home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final label = SbTheme.mono(fontSize: 10.5, color: c.textDim).copyWith(letterSpacing: 1.05);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.separator)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The label and "all": a row as tall as a finger's tap, so "all" can be hit; its text on the 16 gutter.
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Row(
              children: [
                Expanded(child: Text(l10n.railLabel(home.agents.length, home.busy), style: label, maxLines: 1)),
                InkWell(
                  key: const Key('to-sessions'),
                  onTap: () => context.push(Routes.sessions),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l10n.railAll, style: label),
                          const SizedBox(width: 2),
                          SbIcon('chev-right', size: 12, color: c.textDim),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, box) {
              // Two tiles and 40 % of the third in view, at the design's 152 on a 390 pt phone.
              final width = ((box.maxWidth - 32) / 2.4).clamp(140.0, 184.0);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, a) in home.agents.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      SbAgentTile(
                        key: Key('tile-${a.agentId}'),
                        width: width,
                        sprite: a.sprite,
                        name: a.title,
                        status: a.statusText(context),
                        dot: a.dot,
                        pointed: home.pointed?.agentId == a.agentId,
                        semanticsLabel: a.semanticsLabel(context),
                        pointLabel: l10n.pointAt,
                        openLabel: l10n.open,
                        onPoint: () => togglePoint(ref, a, pointedId: home.pointed?.agentId),
                        onOpen: () => openLens(context, a),
                        onLongPress: () => showAgentActions(context, ref, a, pointedId: home.pointed?.agentId),
                        // The sysop's summary first, else the agent's own words; every tile keeps the room when any
                        // has one.
                        note: home.agents.any((x) => x.line != null) ? (a.line ?? '') : null,
                        noteTone: a.noteTone,
                        noteDim: a.summary?.stale ?? false,
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
