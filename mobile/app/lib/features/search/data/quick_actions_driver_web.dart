import '../domain/quick_action.dart';
import 'quick_actions_driver.dart';

/// Web no-op [QuickActionsDriver]: home screen icon quick actions exist only on iOS and Android.
final class WebQuickActionsDriver implements QuickActionsDriver {
  const WebQuickActionsDriver();

  @override
  Future<void> initialize(QuickActionCallback onAction) async {}

  @override
  Future<void> setShortcutItems(List<QuickActionShortcut> items) async {}
}

QuickActionsDriver createPlatformQuickActionsDriver() => const WebQuickActionsDriver();
