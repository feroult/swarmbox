import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/application/sessions_provider.dart';
import '../../connection/presentation/health_words.dart';
import '../application/box_hub_provider.dart';

/// The Box hub's header, as a device's own page opens: the box's mark, its name, its state in words (the link, then
/// its agents) and its release. One sentence for a screen reader.
class HubHeader extends ConsumerWidget {
  const HubHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final hub = ref.watch(boxHubProvider);
    final sessions = ref.watch(sessionsProvider);
    final status = [
      ?healthWord(context, hub.health),
      if (sessions != null) l10n.homeSubAgents(sessions.agentCount),
      if (sessions != null && sessions.busy > 0) l10n.homeSubBusy(sessions.busy),
    ].join(' · ');
    final version = hub.boxVersion == null ? null : l10n.hubHeaderVersion(hub.boxVersion!);
    final name = hub.boxName ?? l10n.hubTitle;
    return Semantics(
      container: true,
      label: [name, if (status.isNotEmpty) status, ?version].join(', '),
      child: ExcludeSemantics(
        child: Padding(
          key: const Key('hub-header'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(16)),
                child: const SbCubeMark(size: 40),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.sans(fontSize: 20, height: 25 / 20, fontWeight: FontWeight.w700, color: c.text),
                    ),
                    if (status.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          SbStateDot(healthDot(hub.health)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              status,
                              style: SbTheme.sans(fontSize: 14, height: 19 / 14, color: c.textMuted),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (version != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        version,
                        style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
