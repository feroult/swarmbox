import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/presentation/screen_anchor.dart';

/// The end card of the demo's story (M80): once the worktree is merged, a sheet says what the person just did and
/// offers Connect your own box (pushes Connect; pairing there ends the demo) or Keep exploring (the demo stays). A
/// bottom sheet with a drag handle, swiped down to dismiss; the primary action is at the bottom, under the thumb.
Future<void> showDemoStoryEnd(BuildContext context, Haptics haptics) async {
  haptics.notify();
  final connect = await showSbSheet<bool>(
    context,
    builder: (sheet, _) => const ScreenAnchor(ScreenIds.demoStoryEndSheet, child: _DemoStoryEnd()),
  );
  if (connect == true && context.mounted) await context.push(Routes.connect);
}

class _DemoStoryEnd extends StatelessWidget {
  const _DemoStoryEnd();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: DecoratedBox(
              decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.14), shape: BoxShape.circle),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Icon(Icons.merge_rounded, size: 32, color: c.accent),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              l10n.demoStoryEndTitle,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 22, height: 28 / 22, fontWeight: FontWeight.w700, color: c.text),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.demoStoryEndBody,
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('demo-story-connect'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Semantics(identifier: 'demo-story.connect', child: Text(l10n.demoStoryEndConnect)),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('demo-story-stay'),
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: c.textMuted,
              textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.demoStoryEndStay),
          ),
        ],
      ),
    );
  }
}
