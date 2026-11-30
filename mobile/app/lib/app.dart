import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'core/l10n/l10n.dart';
import 'features/settings/application/theme_flavor.dart';
import 'router/router.dart';

class SwarmBoxApp extends ConsumerWidget {
  const SwarmBoxApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      // One theme, the flavour's: it scales to the box's other palettes and to following the box's theme. MaterialApp
      // animates the change.
      theme: SbTheme.of(ref.watch(themeFlavorProvider)),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: ref.watch(routerProvider),
      scrollBehavior: const SbScrollBehavior(),
    );
  }
}
