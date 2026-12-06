import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/presentation/set_list.dart';

/// Settings' Feedback: haptics on or off (holding to allow, Deny, Speak, pulling to refresh, an approval arriving),
/// kept on this device. Where the device has no haptics (the web) the switch is off and says why.
class FeedbackSection extends ConsumerWidget {
  const FeedbackSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final haptics = ref.watch(hapticsProvider);
    final available = ref.watch(hapticEngineProvider).available;
    void set(bool on) {
      ref.read(hapticsEnabledProvider.notifier).set(on: on);
      if (on) ref.read(hapticsProvider).selection(); // felt as it turns on
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.feedbackSection),
        SetGroup(
          children: [
            SetRow(
              key: const Key('haptics-row'),
              label: l10n.feedbackHaptics,
              chevron: false,
              trailing: adaptiveSwitch(
                key: const Key('haptics-switch'),
                value: available && haptics.enabled,
                onChanged: available ? set : null,
              ),
            ),
          ],
        ),
        SetFoot(available ? l10n.feedbackHapticsLine : l10n.feedbackHapticsNone),
      ],
    );
  }
}
