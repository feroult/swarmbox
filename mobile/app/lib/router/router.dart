import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/hello/presentation/hello_screen.dart';

/// The app's routes. Built once: a guard that depends on state (pairing, the app lock) must read it in `redirect` and
/// re-run through `refreshListenable`, never `ref.watch` here, which would rebuild the router and lose the navigation.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (context, state) => const HelloScreen())],
  );
  ref.onDispose(router.dispose);
  return router;
});
