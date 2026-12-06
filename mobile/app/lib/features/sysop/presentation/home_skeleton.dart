import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../common/presentation/screen_frame.dart';
import '../../connection/application/connection_provider.dart';

/// Home before the app knows its box (the paired boxes still being read): the shape of home in quiet, breathing
/// blocks (the head, the sysop's card, a few agents), not a blank screen; slow, it says so and offers Retry (M67).
class HomeSkeleton extends ConsumerWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    Widget card({required double height, required Widget child}) => Container(
      height: height,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.separator),
      ),
      child: child,
    );
    Widget agent(double titleWidth) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: card(
        height: 102,
        child: Row(
          children: [
            const SbSkeleton(width: 44, height: 44, radius: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SbSkeleton(width: titleWidth, height: 13),
                  const SizedBox(height: 10),
                  const SbSkeleton(height: 10),
                  const SizedBox(height: 6),
                  const SbSkeleton(width: 120, height: 10),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      key: const Key('home-skeleton'),
      body: AdaptiveSafeArea(
        child: LoadingSlot(
          label: context.l10n.homeStateLoading,
          onRetry: ref.read(pairedBoxesRetryProvider),
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              const Row(
                children: [
                  SbSkeleton.circle(size: 28),
                  SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SbSkeleton(width: 110, height: 15),
                      SizedBox(height: 6),
                      SbSkeleton(width: 170, height: 9),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              card(
                height: 150,
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SbSkeleton(width: 44, height: 44, radius: 12),
                        SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SbSkeleton(width: 90, height: 9),
                            SizedBox(height: 8),
                            SbSkeleton(width: 70, height: 14),
                          ],
                        ),
                      ],
                    ),
                    SizedBox(height: 14),
                    SbSkeleton(height: 11),
                    SizedBox(height: 7),
                    SbSkeleton(width: 200, height: 11),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Align(alignment: Alignment.centerLeft, child: SbSkeleton(width: 96, height: 9)),
              const SizedBox(height: 14),
              agent(150),
              agent(110),
              agent(170),
            ],
          ),
        ),
      ),
    );
  }
}
