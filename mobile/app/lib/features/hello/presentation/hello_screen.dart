import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/theme/theme_flavor.dart';

/// The first screen: proof that the app, its packages and its theme are wired.
class HelloScreen extends ConsumerWidget {
  const HelloScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final flavor = ref.watch(themeFlavorProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // The type follows the design's TYPE table (mobile/docs/design/index.html).
                Text(
                  'SWARMBOX · $apiBasePath', // word mark: mono 12 · 700 · +0.1em
                  style: SbTheme.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.accent,
                  ).copyWith(letterSpacing: 1.2),
                ),
                const SizedBox(height: 12),
                Text(
                  'SwarmBox', // hero: sans 22/28 · 650 (600, the nearest bundled weight)
                  style: SbTheme.sans(
                    fontSize: 22,
                    height: 28 / 22,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                  ).copyWith(letterSpacing: -0.22),
                ),
                const SizedBox(height: 4),
                Text(
                  'Hello from the box', // prose: sans 14/21 · 400
                  style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
                ),
                const SizedBox(height: 24),
                Container(
                  // a chip: mono 11.5/16, surface-2, radius 9, 32 high
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(9)),
                  child: Text(
                    'protocol $protocolVersion',
                    key: const Key('protocol-version'),
                    style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textMuted),
                  ),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  key: const Key('toggle-theme'),
                  onPressed: () => ref.read(themeFlavorProvider.notifier).toggle(),
                  child: Text(flavor == SbFlavor.mocha ? 'Switch to Latte' : 'Switch to Mocha'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
