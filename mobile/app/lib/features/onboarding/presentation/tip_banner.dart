import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../application/onboarding_provider.dart';
import '../domain/onboarding.dart';

/// A tip in context, once: a banner in the flow of the screen (never a tooltip or a coach mark over the UI), with a
/// close button. Nothing at all once [tip] was dismissed or acted on.
class TipBanner extends ConsumerWidget {
  const TipBanner({super.key, required this.tip, required this.text, this.icon = Icons.touch_app_rounded});

  final Tip tip;
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(tipDueProvider(tip))) return const SizedBox.shrink();
    final c = SbColors.of(context);
    return Semantics(
      container: true,
      child: DecoratedBox(
        key: Key('tip-${tip.name}'),
        decoration: BoxDecoration(
          color: c.accentBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.accent.withValues(alpha: 0.35)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: c.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    text,
                    style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.text),
                  ),
                ),
              ),
              IconButton(
                key: Key('tip-${tip.name}-dismiss'),
                constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                tooltip: null,
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: c.textMuted,
                  semanticLabel: context.l10n.onboardingTipDismiss,
                ),
                onPressed: () => ref.read(onboardingProvider.notifier).tipSeen(tip),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
