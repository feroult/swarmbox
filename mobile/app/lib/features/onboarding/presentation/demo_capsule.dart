import 'package:flutter/rendering.dart';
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

  /// What it takes of the screen's height: what a list under it leaves free at its end, so it never covers content.
  static const double height = 56;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(demoCapsuleProvider)) return const SizedBox.shrink();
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
          height: DemoCapsule.height,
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

/// Home's list with the demo's capsule floating over its foot (a phone held upright): it hides while the list scrolls
/// down and comes back on the way up or at the list's end, as Safari's toolbar does. The list leaves
/// [DemoCapsule.height] free at its end, so the capsule never covers its last card. Outside the demo: [child] alone.
class DemoCapsuleOverlay extends ConsumerStatefulWidget {
  const DemoCapsuleOverlay({super.key, this.enabled = true, required this.child});

  /// False where the capsule stands elsewhere (a tablet's head, a phone on its side): [child] alone.
  final bool enabled;
  final Widget child;

  @override
  ConsumerState<DemoCapsuleOverlay> createState() => _DemoCapsuleOverlayState();
}

class _DemoCapsuleOverlayState extends ConsumerState<DemoCapsuleOverlay> {
  bool _shown = true;

  void _show(bool shown) {
    if (shown != _shown) setState(() => _shown = shown);
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.reverse) _show(false);
      if (n.direction == ScrollDirection.forward) _show(true);
    }
    // At either end there is nothing under it to read past: it returns.
    if (n is ScrollUpdateNotification && (n.metrics.extentAfter < 1 || n.metrics.extentBefore < 1)) _show(true);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !ref.watch(demoCapsuleProvider)) return widget.child;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final bg = SbColors.of(context).background;
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 200);
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          Positioned.fill(child: widget.child),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !_shown,
              child: ExcludeSemantics(
                excluding: !_shown,
                child: AnimatedSlide(
                  key: const Key('demo-capsule-slide'),
                  offset: _shown ? Offset.zero : const Offset(0, 1),
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: _shown ? 1 : 0,
                    duration: duration,
                    // What scrolls under it fades into the screen's background, as under a toolbar, instead of
                    // meeting the pill's edge.
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [bg.withValues(alpha: 0), bg.withValues(alpha: 0.92), bg],
                          stops: const [0, 0.45, 1],
                        ),
                      ),
                      child: const DemoCapsule(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
