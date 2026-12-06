import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../domain/agent_card.dart';

/// Opens an agent's Lens: what a tap on it does, on the rail, in Sessions and in the conversation (ux §4).
void openLens(BuildContext context, AgentCard agent) => context.push(Routes.lens(agent.agentId));

/// Points the sysop at [agent], or clears it when it is the one pointed at ([pointedId]).
void togglePoint(WidgetRef ref, AgentCard agent, {String? pointedId}) =>
    ref.read(pointedAgentProvider.notifier).toggle(agent.agentId, current: pointedId);

/// The quick actions of a long press on an agent (ux §4): point the sysop at it (or stop), open its Lens. The others
/// (rename, merge, close) come with their waves.
Future<void> showAgentActions(BuildContext context, WidgetRef ref, AgentCard agent, {String? pointedId}) =>
    showSbSheet<void>(
      context,
      builder: (sheet, _) {
        final c = SbColors.of(sheet);
        final l10n = sheet.l10n;
        final pointed = pointedId == agent.agentId;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Row(
                    children: [
                      SbSprite(agent.sprite, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          agent.title, // mono 13 · 700, as a row's name
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.mono(
                            fontSize: 13,
                            height: 16 / 13,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ColoredBox(
                    color: c.surfaceRaised,
                    child: Column(
                      children: [
                        _ActionRow(
                          key: const Key('quick-point'),
                          icon: 'mic',
                          label: pointed ? l10n.quickUnpoint : l10n.quickPoint,
                          onTap: () {
                            Navigator.of(sheet).pop();
                            togglePoint(ref, agent, pointedId: pointedId);
                          },
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 44),
                          child: Container(height: 1, color: c.separator),
                        ),
                        _ActionRow(
                          key: const Key('quick-open'),
                          icon: 'expand',
                          label: l10n.quickOpen,
                          onTap: () {
                            Navigator.of(sheet).pop();
                            openLens(context, agent);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

/// A row of the quick actions: the design's `.set-row`, 48 high, an icon on the 16 grid and the action in sans 15.
class _ActionRow extends StatelessWidget {
  const _ActionRow({super.key, required this.icon, required this.label, required this.onTap});

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: Center(child: SbIcon(icon, size: 16, color: c.accent)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
