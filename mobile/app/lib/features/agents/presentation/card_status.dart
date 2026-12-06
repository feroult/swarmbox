import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';

/// One of a card's states: its platform icon and its word, in its tone (never colour alone). Every state takes this
/// same form, a word and no pill; what a state lets you do is the card's footer row ([CardNextStep]).
class CardStateChip extends StatelessWidget {
  const CardStateChip({super.key, required this.state, required this.text, this.bold = false});

  final SbState state;
  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final tone = SbStateIcon.toneOf(c, state);
    return Row(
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
  }
}

/// The line under a card that needs you: its one next step, which a tap does (or, stuck?, why it says so).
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
