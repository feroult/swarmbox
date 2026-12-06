import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/agent_detail/presentation/lens_screen.dart';
import '../features/agent_detail/presentation/terminal_screen.dart';
import '../features/common/presentation/not_found_screen.dart';
import '../features/connection/presentation/connection_screen.dart';
import '../features/pairing/presentation/connect_screen.dart';
import '../features/previews/presentation/previews_screen.dart';
import '../features/settings/presentation/autonomy_screen.dart';
import '../features/settings/presentation/language_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/sysop/presentation/sysop_chat_screen.dart';
import '../features/sysop/presentation/sysop_screen.dart';
import '../features/usage/presentation/usage_breakdown_screen.dart';
import '../features/usage/presentation/usage_screen.dart';
import 'routes.dart';

/// The app's routes. Every screen is a child of the sysop's, so a deep link builds the way back to it.
///
/// Built once: a guard that depends on state (pairing, the app lock) must read it in `redirect` and re-run through
/// `refreshListenable`, never `ref.watch` here, which would rebuild the router and lose the navigation.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    errorBuilder: (context, state) => NotFoundScreen(location: state.uri.toString()),
    routes: [
      GoRoute(
        path: Routes.sysop,
        builder: (context, state) => const SysopScreen(),
        routes: [
          GoRoute(path: Routes.sysopChat.substring(1), builder: (context, state) => const SysopChatScreen()),
          GoRoute(path: Routes.settings.substring(1), builder: (context, state) => const SettingsScreen()),
          GoRoute(path: Routes.connect.substring(1), builder: (context, state) => const ConnectScreen()),
          GoRoute(path: Routes.connection.substring(1), builder: (context, state) => const ConnectionScreen()),
          GoRoute(
            path: Routes.lensPattern.substring(1),
            builder: (context, state) => LensScreen(agentId: state.pathParameters['agentId']!),
            routes: [
              GoRoute(
                path: Routes.terminalPattern,
                builder: (context, state) => TerminalScreen(agentId: state.pathParameters['agentId']!),
              ),
            ],
          ),
          GoRoute(path: Routes.language.substring(1), builder: (context, state) => const LanguageScreen()),
          GoRoute(path: Routes.autonomy.substring(1), builder: (context, state) => const AutonomyScreen()),
          GoRoute(path: Routes.previews.substring(1), builder: (context, state) => const PreviewsScreen()),
          GoRoute(
            path: Routes.usage.substring(1),
            builder: (context, state) => const UsageScreen(),
            routes: [
              GoRoute(
                path: Routes.usageBreakdownPattern,
                builder: (context, state) {
                  final kind = UsageBreakdownKind.values.asNameMap()[state.pathParameters['kind']];
                  return kind == null
                      ? NotFoundScreen(location: state.uri.toString())
                      : UsageBreakdownScreen(kind: kind);
                },
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
