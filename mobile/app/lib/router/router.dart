import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/admin/presentation/addons_screen.dart';
import '../features/admin/presentation/model_search_screen.dart';
import '../features/admin/presentation/models_screen.dart';
import '../features/admin/presentation/packages_screen.dart';
import '../features/admin/presentation/restart_screen.dart';
import '../features/admin/presentation/stacks_screen.dart';
import '../features/agent_detail/presentation/lens_screen.dart';
import '../features/agent_detail/presentation/terminal_screen.dart';
import '../features/agents/presentation/repo_context_screen.dart';
import '../features/common/presentation/not_found_screen.dart';
import '../features/common/presentation/screen_anchor.dart';
import '../features/common/presentation/two_pane.dart';
import '../features/connection/presentation/connection_screen.dart';
import '../features/files/domain/file_doc.dart';
import '../features/files/presentation/file_viewer_screen.dart';
import '../features/files/presentation/folder_screen.dart';
import '../features/files/presentation/web_render_view.dart';
import '../features/hub/presentation/box_hub_screen.dart';
import '../features/onboarding/presentation/welcome_screen.dart';
import '../features/pairing/presentation/connect_screen.dart';
import '../features/previews/presentation/previews_screen.dart';
import '../features/search/application/quick_actions_controller.dart';
import '../features/search/domain/quick_action.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/domain/box_settings_info.dart';
import '../features/settings/presentation/autonomy_screen.dart';
import '../features/settings/presentation/box_setting_screen.dart';
import '../features/settings/presentation/language_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/settings/presentation/sysop_choice_screen.dart';
import '../features/settings/presentation/sysop_words.dart';
import '../features/settings/presentation/theme_family_screen.dart';
import '../features/sysop/presentation/sysop_chat_screen.dart';
import '../features/usage/presentation/usage_breakdown_screen.dart';
import '../features/usage/presentation/usage_screen.dart';
import '../features/worktrees/presentation/diff_screen.dart';
import '../features/worktrees/presentation/worktree_screen.dart';
import 'route_probe.dart';
import 'routes.dart';

/// The app's routes. Every screen is a child of the sysop's, so a deep link builds the way back to it.
///
/// They sit in one shell route ([TwoPane]): on a phone its navigator is the whole screen; on an expanded screen home's
/// list stays on the left and the shell's navigator is the detail on the right. Connect and the welcome rise over
/// everything (the root navigator), as a modal flow does.
///
/// Built once: a guard that depends on state (pairing, the app lock) must read it in `redirect` and re-run through
/// `refreshListenable`, never `ref.watch` here, which would rebuild the router and lose the navigation.
final routerProvider = Provider<GoRouter>((ref) {
  final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final router = GoRouter(
    navigatorKey: rootKey,
    errorBuilder: (context, state) => NotFoundScreen(location: state.uri.toString()),
    routes: [
      ShellRoute(
        builder: (context, state, child) => TwoPane(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: Routes.sysop,
            // `/?action=new_session|speak|inbox`: an app icon quick action (or the walk's link to one), done by home
            // once it shows the box; the address goes back to plain home.
            redirect: (context, state) {
              final action = parseQuickActionType(state.uri.queryParameters['action']);
              if (action == null) return null;
              scheduleMicrotask(() => ref.read(pendingQuickActionProvider.notifier).set(action));
              return Routes.sysop;
            },
            builder: (context, state) => const PaneHome(),
            routes: [
              GoRoute(
                path: Routes.sysopChat.substring(1),
                builder: (context, state) => ScreenAnchor(
                  ScreenIds.sysopChat,
                  child: SysopChatScreen(activity: state.uri.queryParameters['view'] == 'activity'),
                ),
              ),
              GoRoute(
                path: Routes.settings.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.settings, child: SettingsScreen()),
              ),
              GoRoute(
                path: Routes.connect.substring(1),
                parentNavigatorKey: rootKey,
                builder: (context, state) => const ConnectScreen(),
              ),
              GoRoute(
                path: Routes.connection.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.connection, child: ConnectionScreen()),
              ),
              GoRoute(
                path: Routes.lensPattern.substring(1),
                builder: (context, state) =>
                    ScreenAnchor(ScreenIds.lens, child: LensScreen(agentId: state.pathParameters['agentId']!)),
                routes: [
                  GoRoute(
                    path: Routes.terminalPattern,
                    builder: (context, state) => ScreenAnchor(
                      ScreenIds.terminal,
                      child: TerminalScreen(
                        key: ValueKey(state.pathParameters['agentId']),
                        agentId: state.pathParameters['agentId']!,
                      ),
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: Routes.language.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.language, child: LanguageScreen()),
              ),
              GoRoute(
                path: Routes.autonomy.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.autonomy, child: AutonomyScreen()),
              ),
              GoRoute(
                path: Routes.sysopSettingPattern.substring(1),
                builder: (context, state) {
                  final kind = SysopChoiceKind.values.asNameMap()[state.pathParameters['kind']];
                  return kind == null
                      ? NotFoundScreen(location: state.uri.toString())
                      : ScreenAnchor(ScreenIds.sysopSetting, child: SysopChoiceScreen(kind: kind));
                },
              ),
              GoRoute(
                path: Routes.box.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.boxHub, child: BoxHubScreen()),
              ),
              GoRoute(
                path: Routes.previews.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.previews, child: PreviewsScreen()),
              ),
              GoRoute(
                path: Routes.usage.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.usage, child: UsageScreen()),
                routes: [
                  GoRoute(
                    path: Routes.usageBreakdownPattern,
                    builder: (context, state) {
                      final kind = UsageBreakdownKind.values.asNameMap()[state.pathParameters['kind']];
                      return kind == null
                          ? NotFoundScreen(location: state.uri.toString())
                          : ScreenAnchor(ScreenIds.usageBreakdown, child: UsageBreakdownScreen(kind: kind));
                    },
                  ),
                ],
              ),
              GoRoute(
                path: Routes.fileViewPath.substring(1),
                pageBuilder: (context, state) {
                  final path = state.uri.queryParameters['path'] ?? '';
                  final extra = state.extra;
                  final screen = ScreenAnchor(
                    ScreenIds.fileViewer,
                    child: FileViewerScreen(
                      path: path,
                      cwd: state.uri.queryParameters['cwd'],
                      siblings: extra is List<String> ? extra : null,
                    ),
                  );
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
                builder: (context, state) => ScreenAnchor(
                  ScreenIds.browse,
                  child: FolderScreen(
                    path: state.uri.queryParameters['path'] ?? '~',
                    agentId: state.uri.queryParameters['agent'],
                  ),
                ),
              ),
              GoRoute(
                path: Routes.welcome.substring(1),
                parentNavigatorKey: rootKey,
                // A full-screen page that rises over Settings (iOS) and closes as it came.
                pageBuilder: (context, state) => MaterialPage<void>(
                  key: state.pageKey,
                  fullscreenDialog: true,
                  child: const WelcomeScreen(pushed: true),
                ),
              ),
              GoRoute(
                path: Routes.boxSettingPattern.substring(1),
                builder: (context, state) {
                  final kind = BoxSettingKind.values.asNameMap()[state.pathParameters['kind']];
                  return kind == null
                      ? NotFoundScreen(location: state.uri.toString())
                      : ScreenAnchor(ScreenIds.boxSetting, child: BoxSettingScreen(kind: kind));
                },
              ),
              GoRoute(
                path: Routes.worktreePattern.substring(1),
                builder: (context, state) => ScreenAnchor(
                  ScreenIds.worktree,
                  child: WorktreeScreen(
                    worktreeId: state.pathParameters['worktreeId']!,
                    openMerge: state.uri.queryParameters['then'] == 'merge',
                  ),
                ),
                routes: [
                  GoRoute(
                    path: Routes.worktreeDiffPattern,
                    builder: (context, state) => ScreenAnchor(
                      ScreenIds.worktreeDiff,
                      child: WorktreeDiffScreen(
                        worktreeId: state.pathParameters['worktreeId']!,
                        file: state.uri.queryParameters['file'] ?? '',
                      ),
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: Routes.settingsTheme.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.settingsTheme, child: ThemeFamilyScreen()),
              ),
              GoRoute(
                path: Routes.adminStacks.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.adminStacks, child: StacksScreen()),
              ),
              GoRoute(
                path: Routes.adminPackages.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.adminPackages, child: PackagesScreen()),
              ),
              GoRoute(
                path: Routes.adminAddons.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.adminAddons, child: AddonsScreen()),
              ),
              GoRoute(
                path: Routes.adminModels.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.adminModels, child: ModelsScreen()),
              ),
              GoRoute(
                path: Routes.adminModelAdd.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.adminModelAdd, child: ModelSearchScreen()),
              ),
              GoRoute(
                path: Routes.adminRestart.substring(1),
                builder: (context, state) => const ScreenAnchor(ScreenIds.adminRestart, child: RestartScreen()),
              ),
              GoRoute(
                path: Routes.search.substring(1),
                builder: (context, state) => ScreenAnchor(
                  ScreenIds.search,
                  child: SearchScreen(initialQuery: state.uri.queryParameters['q'] ?? ''),
                ),
              ),
              GoRoute(
                path: Routes.diagramPath.substring(1),
                builder: (context, state) => ScreenAnchor(
                  ScreenIds.diagram,
                  child: DiagramScreen(source: state.uri.queryParameters['source'] ?? ''),
                ),
              ),
              GoRoute(
                path: Routes.repoContextPattern.substring(1),
                builder: (context, state) => ScreenAnchor(
                  ScreenIds.repoContext,
                  child: RepoContextScreen(repoId: state.pathParameters['repoId']!),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  exposeRouteOnWeb(router);
  ref.onDispose(router.dispose);
  return router;
});
