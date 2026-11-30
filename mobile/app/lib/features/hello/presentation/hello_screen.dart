import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../settings/application/theme_flavor.dart';
import '../application/box_summary.dart';
import '../application/protocol_info.dart';

/// The first screen: proof that the app, its packages and its theme are wired.
class HelloScreen extends ConsumerWidget {
  const HelloScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final flavor = ref.watch(themeFlavorProvider);
    final protocol = ref.watch(protocolInfoProvider);
    final box = ref.watch(boxSummaryProvider);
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
                  'SWARMBOX · ${protocol.basePath}', // word mark (a brand and a path: not translated): mono 12 · 700 · +0.1em
                  style: SbTheme.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.accent,
                  ).copyWith(letterSpacing: 1.2),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.appTitle, // hero: sans 22/28 · 650 (600, the nearest bundled weight)
                  style: SbTheme.sans(
                    fontSize: 22,
                    height: 28 / 22,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                  ).copyWith(letterSpacing: -0.22),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.helloGreeting, // prose: sans 14/21 · 400
                  style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
                ),
                if (box != null) ...[
                  const SizedBox(height: 16),
                  if (box.demo)
                    Text(
                      l10n.demoBadge, // a word mark: mono 12 · 700 · +0.1em
                      key: const Key('demo-badge'),
                      style: SbTheme.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: c.attention,
                      ).copyWith(letterSpacing: 1.2),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.helloBoxSummary(box.name, box.tabs, box.busy), // a status line: mono 11.5/16
                    key: const Key('box-summary'),
                    style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textMuted),
                  ),
                  Text(
                    l10n.helloWaiting(box.waiting),
                    key: const Key('box-waiting'),
                    style: SbTheme.mono(
                      fontSize: 11.5,
                      height: 16 / 11.5,
                      color: box.waiting > 0 ? c.attention : c.textDim,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Container(
                  // a chip: mono 11.5/16, surface-2, radius 9, 32 high
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(9)),
                  child: Text(
                    l10n.protocolVersion(protocol.version),
                    key: const Key('protocol-version'),
                    style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textMuted),
                  ),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  key: const Key('toggle-theme'),
                  onPressed: () => ref.read(themeFlavorProvider.notifier).toggle(),
                  child: Text(l10n.switchTheme(flavor.other.label)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
