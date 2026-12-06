/// App icon quick actions (long press on the home screen app icon on iOS and Android).
enum QuickActionKind {
  newSession('new_session'),
  speak('speak'),
  inbox('inbox');

  const QuickActionKind(this.type);

  /// Wire identifier registered with `quick_actions` and passed in the `/?action=` deep link.
  final String type;
}

/// Parses a `quick_actions` shortcut type or `?action=` query parameter; returns null if unknown.
QuickActionKind? parseQuickActionType(String? type) => switch (type) {
  'new_session' => QuickActionKind.newSession,
  'speak' => QuickActionKind.speak,
  'inbox' => QuickActionKind.inbox,
  _ => null,
};

/// One shortcut item registered with the OS home screen icon menu.
final class QuickActionShortcut {
  const QuickActionShortcut({required this.kind, required this.localizedTitle, this.icon});

  final QuickActionKind kind;
  final String localizedTitle;
  final String? icon;
}
