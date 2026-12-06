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
    if (!ref.read(tipPlacesProvider).claim(Tip.holdToPoint, _place(context, null))) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: TipBanner(tip: Tip.holdToPoint, text: context.l10n.onboardingTipHoldToPoint),
    );
  }
}

/// The first held approval's tip: press and hold to allow (a tap never does), above that approval [approvalId] only, and
/// on the first screen that showed it (the Inbox or the chat, not both). An allow held to its end is the tip learnt
/// (held_action.dart); a dismissal anywhere is too.
class HoldToAllowTip extends ConsumerWidget {
  const HoldToAllowTip({super.key, required this.approvalId});

  final String approvalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(tipDueProvider(Tip.holdToAllow))) return const SizedBox.shrink();
    if (!ref.read(tipPlacesProvider).claim(Tip.holdToAllow, _place(context, approvalId))) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TipBanner(tip: Tip.holdToAllow, text: context.l10n.onboardingTipHoldToAllow),
    );
  }
}

/// A tip's place: the screen it is on and the item it goes with. A screen is named by its page's key (the same each
/// time the router builds it), else by its route's name or kind (a sheet: the Inbox each time it opens).
(Object, String?) _place(BuildContext context, String? item) {
  final route = ModalRoute.of(context);
  final settings = route?.settings;
  final Object screen = switch (settings) {
    Page<Object?>(:final key?) => key,
    RouteSettings(:final name?) => name,
    _ => route?.runtimeType ?? Navigator,
  };
  return (screen, item);
}
