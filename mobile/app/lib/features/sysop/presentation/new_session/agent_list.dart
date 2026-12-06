import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../../core/feedback/haptics.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../common/presentation/set_list.dart';
import '../../application/new_session.dart';
import 'draft.dart';

/// New session › Agent, pushed: each agent of the box with its sprite, its name and one line, the box's default marked,
/// then the shell; the chosen one checked. A tap chooses and goes back to the form.
class NewSessionAgentList extends ConsumerWidget {
  const NewSessionAgentList({super.key, required this.draft});

  final NewSessionDraft draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final agents = ref.watch(newSessionDefaultsProvider).agents;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NewSessionBar(title: l10n.newSessionAgent),
        Expanded(
          child: ListenableBuilder(
            listenable: draft,
            builder: (context, _) => ListView(
              key: const Key('new-session-agent-list'),
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              children: [
                SetGroup(
                  children: [
                    for (final a in agents)
                      Semantics(
                        selected: draft.kind == a.kind,
                        inMutuallyExclusiveGroup: true,
                        child: SetRow(
                          key: Key('new-session-agent-${a.kind}'),
                          leading: SbSprite(a.kind, size: 32),
                          label: newSessionKindName(l10n, a.kind, boxName: a.boxName),
                          detail: a.isDefault
                              ? '${l10n.newSessionAgentLine(a.kind)} · ${l10n.newSessionDefault}'
                              : l10n.newSessionAgentLine(a.kind),
                          chevron: false,
                          trailing: NewSessionCheck(on: draft.kind == a.kind),
                          onTap: () {
                            ref.read(hapticsProvider).selection();
                            draft.chooseKind(a.kind);
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
