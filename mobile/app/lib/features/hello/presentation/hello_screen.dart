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
                Text(
                  'SWARMBOX · $apiBasePath',
                  style: SbTheme.mono(fontSize: 11, fontWeight: FontWeight.w700, color: c.accent)
                      .copyWith(letterSpacing: 1.3),
                ),
                const SizedBox(height: 12),
                Text(
                  'SwarmBox',
                  style: TextStyle(
                    fontSize: 32,
                    height: 40 / 32,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Hello from the box', style: TextStyle(fontSize: 15, height: 22 / 15, color: c.textMuted)),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(9)),
                  child: Text(
                    'protocol $protocolVersion',
                    key: const Key('protocol-version'),
                    style: SbTheme.mono(fontSize: 12, color: c.textMuted),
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
