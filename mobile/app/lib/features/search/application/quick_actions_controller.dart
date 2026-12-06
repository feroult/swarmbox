import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../router/router.dart';
import '../../../router/routes.dart';
import '../../settings/application/locale_choice.dart';
import '../data/quick_actions_driver.dart';
import '../domain/quick_action.dart';

/// Platform driver for home screen app icon quick actions; override in tests.
final quickActionsDriverProvider = Provider<QuickActionsDriver>((ref) => createQuickActionsDriver());

/// Returns the deep-link route for [kind].
String routeForQuickAction(QuickActionKind kind) => Routes.homeAction(kind.type);

/// A pending quick action triggered from the app icon (or a `/?action=` deep link) waiting for Home to execute once.
final pendingQuickActionProvider = NotifierProvider<PendingQuickAction, QuickActionKind?>(PendingQuickAction.new);

class PendingQuickAction extends Notifier<QuickActionKind?> {
  @override
  QuickActionKind? build() => null;

  void set(QuickActionKind kind) => state = kind;

  /// Consumes and returns the pending action if one is queued.
  QuickActionKind? take() {
    final current = state;
    if (current != null) state = null;
    return current;
  }
}

/// Builds the localized shortcut items registered on the app icon.
List<QuickActionShortcut> buildQuickActionShortcuts(AppLocalizations l10n) => [
  QuickActionShortcut(kind: QuickActionKind.newSession, localizedTitle: l10n.quickActionNewSession),
  QuickActionShortcut(kind: QuickActionKind.speak, localizedTitle: l10n.quickActionSpeak),
  QuickActionShortcut(kind: QuickActionKind.inbox, localizedTitle: l10n.quickActionInbox),
];

/// Registers the OS home screen icon quick actions (New session, Speak to the sysop, Inbox) and routes taps to their
/// deep links. Started once from [SwarmBoxApp] / [main].
final quickActionsRuntimeProvider = Provider<void>((ref) {
  final driver = ref.watch(quickActionsDriverProvider);

  void syncShortcuts() {
    final locale =
        ref.read(appLocaleProvider) ??
        resolveAppLocale(
          WidgetsBinding.instance.platformDispatcher.locales,
          AppLocalizations.supportedLocales,
          box: ref.read(boxLanguageProvider),
        );
    final l10n = lookupAppLocalizations(locale);
    unawaited(driver.setShortcutItems(buildQuickActionShortcuts(l10n)));
  }

  void handleAction(String type) {
    final kind = parseQuickActionType(type);
    if (kind == null) return;
    ref.read(pendingQuickActionProvider.notifier).set(kind);
    ref.read(routerProvider).go(routeForQuickAction(kind));
  }

  unawaited(driver.initialize(handleAction));
  syncShortcuts();

  ref
    ..listen(appLocaleProvider, (_, _) => syncShortcuts())
    ..listen(boxLanguageProvider, (_, _) => syncShortcuts());
});
