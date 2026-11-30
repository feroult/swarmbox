import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'core/theme/theme_flavor.dart';
import 'router/router.dart';

class SwarmBoxApp extends ConsumerWidget {
  const SwarmBoxApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flavor = ref.watch(themeFlavorProvider);
    return MaterialApp.router(
      title: 'SwarmBox',
      debugShowCheckedModeBanner: false,
      theme: SbTheme.light(),
      darkTheme: SbTheme.dark(),
      themeMode: flavor == SbFlavor.mocha ? ThemeMode.dark : ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
