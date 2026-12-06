import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../application/onboarding_provider.dart';

/// While the demo box is shown: a capsule above home's dock, "Demo · Connect your box", that pushes Connect (pairing
/// there ends the demo; Back stays in it). Nothing outside the demo.
class DemoCapsule extends ConsumerWidget {
  const DemoCapsule({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(inDemoProvider)) return const SizedBox.shrink();
    final c = SbColors.of(context);
    final l10n = context.l10n;
    // The pill is 36 high; what a thumb can hit is 48 (the space around it takes the tap too).
    return Semantics(
      button: true,
      hint: l10n.onboardingDemoCapsuleHint,
      child: GestureDetector(
        key: const Key('demo-capsule'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          ref.read(hapticsProvider).selection();
          context.push(Routes.connect);
        },
        child: SizedBox(
          height: 48,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: c.surfaceRaised,
                shape: StadiumBorder(side: BorderSide(color: c.accent.withValues(alpha: 0.45))),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.science_rounded, size: 16, color: c.accent),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.onboardingDemoCapsule,
                        overflow: TextOverflow.ellipsis,
                        style: SbTheme.sans(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: c.text),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
