import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show PresenceState;
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'core/connection/box_link.dart';
import 'core/l10n/l10n.dart';
import 'core/platform/platform_look.dart';
import 'features/agent_detail/application/summary_log.dart';
import 'features/agents/application/needs_you_haptics.dart';
import 'features/notifications/application/notifications_controller.dart';
import 'features/settings/application/locale_choice.dart';
import 'features/settings/application/theme_flavor.dart';
import 'features/sysop/application/approval_haptics.dart';
import 'features/sysop/application/status_announcer.dart';
import 'features/sysop/application/summary_notes.dart';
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
    // Back in the foreground: the link tries again now, not at its backoff's time (02, "The connection layer"),
    // and reports foreground/background presence for attention routing (1.6).
    _lifecycle = AppLifecycleListener(
      onResume: () {
        final link = ref.read(boxLinkProvider);
        link?.wake();
        link?.sendPresence(PresenceState.foreground, agentId: ref.read(activeLensProvider).agentId);
      },
      onPause: () => ref.read(boxLinkProvider)?.sendPresence(PresenceState.background),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The summaries of each tab, live sysop.notify notices, local notifications and the app badge run from the start.
    ref
      ..listen(summaryLogProvider, (_, _) {})
      ..listen(sysopNoticesProvider, (_, _) {})
      ..listen(approvalHapticsProvider, (_, _) {}) // an approval arriving while the app is in front is felt
      ..listen(needsYouHapticsProvider, (_, _) {}) // so is a tab that comes to need you (blocked, failed)
      ..listen(notificationsRuntimeProvider, (_, _) {}) // local notifications without asking permission on launch
      ..listen(appBadgeProvider, (_, _) {}); // app icon badge equals the Inbox count
    final look = ref.watch(platformLookProvider);
    final boxLanguage = ref.watch(boxLanguageProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      // Latte is the light theme and Mocha the dark one; the choice in Settings says which, or the system does.
      // MaterialApp animates the change.
      theme: SbTheme.light().copyWith(platform: look),
      darkTheme: SbTheme.dark().copyWith(platform: look),
      themeMode: ref.watch(themeChoiceProvider).mode,
      // The app's strings, and material_ui's own Material and Cupertino words (flutter_localizations' are another
      // MaterialLocalizations type, which material_ui's widgets do not read).
      localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
      locale: ref.watch(appLocaleProvider), // null: the phone's language (the system's per-app choice included)
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: (device, supported) => resolveAppLocale(device, supported, box: boxLanguage),
      routerConfig: ref.watch(routerProvider),
      scrollBehavior: const SbScrollBehavior(),
      // The status-bar and navigation-bar icons follow the flavour on screen (dark icons on Latte).
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SbFlavor.of(Theme.of(context).brightness).systemOverlayStyle,
        child: _StatusAnnouncerHost(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}

/// Speaks status changes (blocked/finished agents, new approvals) to screen readers using the active locale and view.
class _StatusAnnouncerHost extends ConsumerWidget {
  const _StatusAnnouncerHost({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<List<StatusAnnouncement>>(statusAnnouncementBatchProvider, (_, batch) {
      if (batch.isEmpty) return;
      final l10n = AppLocalizations.of(context);
      final sink = ref.read(announceSinkProvider);
      final view = View.of(context);
      final dir = Directionality.of(context);
      for (final item in batch) {
        sink(view, item.speak(l10n), dir);
      }
    });
    return child;
  }
}
