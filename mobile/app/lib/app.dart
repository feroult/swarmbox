import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'core/connection/box_link.dart';
import 'core/l10n/l10n.dart';
import 'features/agent_detail/application/summary_log.dart';
import 'features/settings/application/theme_flavor.dart';
import 'router/router.dart';

class SwarmBoxApp extends ConsumerStatefulWidget {
  const SwarmBoxApp({super.key});

  @override
  ConsumerState<SwarmBoxApp> createState() => _SwarmBoxAppState();
}

class _SwarmBoxAppState extends ConsumerState<SwarmBoxApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Back in the foreground: the link tries again now, not at its backoff's time (02, "The connection layer").
    _lifecycle = AppLifecycleListener(onResume: () => ref.read(boxLinkProvider)?.wake());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The summaries of each tab are kept from the start, for the Lens's timeline.
    ref.listen(summaryLogProvider, (_, _) {});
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
