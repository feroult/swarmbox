import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../agent_detail/application/lens_provider.dart';
import '../domain/agent_card.dart';

/// One of a card's states: its platform icon and its word, in its tone (never colour alone). With [onTap] (stuck) it
/// is a button with a 48 px target that explains itself.
class CardStateChip extends StatelessWidget {
  const CardStateChip({super.key, required this.state, required this.text, this.onTap, this.hint, this.bold = false});

  final SbState state;
  final String text;
  final VoidCallback? onTap;
  final String? hint;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final tone = SbStateIcon.toneOf(c, state);
    final chip = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SbStateIcon(state, size: 13),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SbTheme.mono(
              fontSize: bold ? 11 : 10.5,
              height: 14 / 10.5,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              color: tone,
            ),
          ),
        ),
      ],
    );
    if (onTap == null) return chip;
    return Semantics(
      container: true,
      button: true,
      label: text,
      hint: hint,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          // The chip stays small to the eye; its target reaches 48 px tall around it.
          constraints: const BoxConstraints(minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
          child: chip,
        ),
      ),
    );
  }
}

/// The line under a card that needs you: its one next step, which a tap does.
class CardNextStep extends StatelessWidget {
  const CardNextStep({super.key, required this.text, required this.tone, required this.onTap});

  final String text;
  final Color tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: text,
    hint: context.l10n.cardNextHint,
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.08),
          border: Border(top: BorderSide(color: tone.withValues(alpha: 0.25))),
        ),
        child: Row(
          children: [
            Icon(Icons.subdirectory_arrow_right_rounded, size: 16, color: tone),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.sans(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: tone),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: tone),
          ],
        ),
      ),
    ),
  );
}

/// The haptic of an agent that comes to need you: the strongest tap, as the system's own alerts.
Future<void> needsYouHaptic() => HapticFeedback.heavyImpact();

/// Why a card says `stuck?`: a sheet that explains it, with the way to check on the agent.
Future<void> showStuckSheet(BuildContext context, AgentCard card, {required VoidCallback onOpen}) {
  unawaited(HapticFeedback.selectionClick());
  return showSbSheet<void>(
    context,
    builder: (sheet, _) => _StuckSheet(
      card: card,
      onOpen: () {
        Navigator.of(sheet).pop();
        onOpen();
      },
    ),
  );
}

class _StuckSheet extends ConsumerWidget {
  const _StuckSheet({required this.card, required this.onOpen});

  final AgentCard card;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final silent = ref.watch(elapsedProvider(card.since)) ?? Duration.zero;
    return SafeArea(
      key: const Key('stuck-sheet'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SbStateIcon(SbState.stuck, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.cardStuckTitle,
                      style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              card.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.cardStuckBody(silent.inMinutes),
              style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('stuck-open'),
              onPressed: onOpen,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: c.accentStrong,
                foregroundColor: c.onAccentStrong,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(l10n.cardStuckOpen, style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
