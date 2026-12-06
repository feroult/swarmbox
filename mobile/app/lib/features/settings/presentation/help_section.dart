import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/shortcuts/shortcuts_sheet.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';
import '../../onboarding/application/onboarding_provider.dart';

/// Settings › Help: the welcome again (a full-screen page), the hardware keyboard's shortcuts (a sheet), the tips again
/// (each once more, where it helps), and, in the demo, the way out of it (to the paired box, or Connect).
class HelpSection extends ConsumerWidget {
  const HelpSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.onboardingHelpSection),
        SetGroup(
          children: [
            SetRow(
              key: const Key('help-welcome'),
              label: l10n.onboardingShowWelcome,
              onTap: () => context.push(Routes.welcome),
            ),
            SetRow(
              key: const Key('help-shortcuts'),
              label: l10n.shortcutsRow,
              onTap: () => showShortcutsSheet(context),
            ),
            SetRow(
              key: const Key('help-reset-tips'),
              label: l10n.onboardingResetTips,
              chevron: false,
              onTap: () {
                ref.read(onboardingProvider.notifier).resetTips();
                ref.read(hapticsProvider).selection();
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(content: Text(l10n.onboardingTipsReset), duration: const Duration(seconds: 2)),
                  );
              },
            ),
            if (ref.watch(inDemoProvider))
              SetRow(
                key: const Key('help-leave-demo'),
                label: l10n.onboardingLeaveDemo,
                chevron: false,
                onTap: () {
                  ref.read(hapticsProvider).light();
                  ref.read(demoActionsProvider).leave();
                  context.go(Routes.sysop); // home: the paired box, or Connect
                },
              ),
          ],
        ),
        SetFoot(l10n.onboardingHelpLine),
      ],
    );
  }
}
