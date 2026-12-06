import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/agent_detail/presentation/lens_screen.dart';
import '../features/agent_detail/presentation/terminal_screen.dart';
import '../features/common/presentation/not_found_screen.dart';
import '../features/connection/presentation/connection_screen.dart';
import '../features/files/domain/file_doc.dart';
import '../features/files/presentation/file_viewer_screen.dart';
import '../features/files/presentation/folder_screen.dart';
import '../features/hub/presentation/box_hub_screen.dart';
import '../features/onboarding/presentation/welcome_screen.dart';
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
          GoRoute(path: Routes.box.substring(1), builder: (context, state) => const BoxHubScreen()),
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
          GoRoute(
            path: Routes.fileViewPath.substring(1),
            pageBuilder: (context, state) {
              final path = state.uri.queryParameters['path'] ?? '';
              final screen = FileViewerScreen(path: path, cwd: state.uri.queryParameters['cwd']);
              // A picture opens as Photos opens one: fading in over the page it was in, which shows through as it is
              // dragged down to close. Any other file is a pushed page, with the platform's transition and back swipe.
              return looksLikeImage(path)
                  ? CustomTransitionPage<void>(
                      key: state.pageKey,
                      opaque: false,
                      transitionDuration: const Duration(milliseconds: 200),
                      reverseTransitionDuration: const Duration(milliseconds: 160),
                      transitionsBuilder: (context, animation, _, child) =>
                          FadeTransition(opacity: animation, child: child),
                      child: screen,
                    )
                  : MaterialPage<void>(key: state.pageKey, child: screen);
            },
          ),
          GoRoute(
            path: Routes.filesBrowse.substring(1),
            builder: (context, state) => FolderScreen(
              path: state.uri.queryParameters['path'] ?? '~',
              agentId: state.uri.queryParameters['agent'],
            ),
          ),
          GoRoute(
            path: Routes.welcome.substring(1),
            // A full-screen page that rises over Settings (iOS) and closes as it came.
            pageBuilder: (context, state) => MaterialPage<void>(
              key: state.pageKey,
              fullscreenDialog: true,
              child: const WelcomeScreen(pushed: true),
            ),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
