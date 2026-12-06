import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../application/onboarding_provider.dart';
import '../domain/onboarding.dart';
import 'tip_banner.dart';

/// Home's tip, the first time it shows an agent: hold an agent to point the sysop at it. Pointing at one (by a hold, a
/// swipe or its sheet) is the tip learnt: it goes for good, as a dismissal does.
class HoldToPointTip extends ConsumerWidget {
  const HoldToPointTip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(pointedAgentProvider, (_, next) {
      if (next is Chosen && next.agentId != null) ref.read(onboardingProvider.notifier).tipSeen(Tip.holdToPoint);
    });
    if (!ref.watch(tipDueProvider(Tip.holdToPoint))) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: TipBanner(tip: Tip.holdToPoint, text: context.l10n.onboardingTipHoldToPoint),
    );
  }
}

/// The first held approval's tip: press and hold to allow (a tap never does). An allow held to its end is the tip
/// learnt (held_action.dart).
class HoldToAllowTip extends ConsumerWidget {
  const HoldToAllowTip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(tipDueProvider(Tip.holdToAllow))) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TipBanner(tip: Tip.holdToAllow, text: context.l10n.onboardingTipHoldToAllow),
    );
  }
}
