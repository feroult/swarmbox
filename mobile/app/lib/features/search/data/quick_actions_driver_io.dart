import 'package:flutter/foundation.dart';
import 'package:quick_actions/quick_actions.dart';

import '../domain/quick_action.dart';
import 'quick_actions_driver.dart';

/// Native mobile [QuickActionsDriver] backed by `package:quick_actions` (iOS and Android only).
final class IoQuickActionsDriver implements QuickActionsDriver {
  IoQuickActionsDriver() : _plugin = const QuickActions();

  final QuickActions _plugin;

  bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  @override
  Future<void> initialize(QuickActionCallback onAction) async {
    if (!_supported) return;
    try {
      await _plugin.initialize(onAction);
    } on Object {
      // Ignore if platform channel is unavailable (e.g. headless test environments).
    }
  }

  @override
  Future<void> setShortcutItems(List<QuickActionShortcut> items) async {
    if (!_supported) return;
    try {
      await _plugin.setShortcutItems([
        for (final item in items)
          ShortcutItem(type: item.kind.type, localizedTitle: item.localizedTitle, icon: item.icon),
      ]);
    } on Object {
      // Best-effort shortcut registration.
    }
  }
}

QuickActionsDriver createPlatformQuickActionsDriver() => IoQuickActionsDriver();
