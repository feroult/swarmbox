import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The app's hardware-keyboard shortcuts (mobile plan M30), as an iPad or an Android tablet with a keyboard expects
/// them. Each command answers ⌘ (iPad, Mac keyboards) and Ctrl (Android, PC keyboards); the list shows the one of the
/// platform's look.
enum AppShortcut {
  /// ⌘K: home's search field.
  search,

  /// ⌘N: the New session sheet.
  newSession,

  /// ⌘1 … ⌘9: the agent at that place on home.
  agent,

  /// ⌘,: Settings.
  settings,

  /// Esc or ⌘[: back, or close the sheet on top.
  back,

  /// The arrows: move the selection (the focus) through a list.
  move,

  /// Return: open the selection.
  open,

  /// ⌘/: the list of these shortcuts.
  help,
}

class SearchIntent extends Intent {
  const SearchIntent();
}

class NewSessionIntent extends Intent {
  const NewSessionIntent();
}

/// The agent at [index] (0-based) among home's agents.
class OpenAgentIntent extends Intent {
  const OpenAgentIntent(this.index);
  final int index;
}

class SettingsIntent extends Intent {
  const SettingsIntent();
}

class BackIntent extends Intent {
  const BackIntent();
}

class ShowShortcutsIntent extends Intent {
  const ShowShortcutsIntent();
}

/// An arrow: the focus moves that way (to the first row when nothing has it yet).
class MoveSelectionIntent extends Intent {
  const MoveSelectionIntent(this.direction);
  final TraversalDirection direction;
}

/// Return: what has the focus is activated (a row opens).
class OpenSelectionIntent extends Intent {
  const OpenSelectionIntent();
}

const _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

/// The key bindings, for a [Shortcuts] widget.
Map<ShortcutActivator, Intent> appShortcutBindings() {
  final bindings = <ShortcutActivator, Intent>{
    const SingleActivator(LogicalKeyboardKey.escape): const BackIntent(),
    for (final dir in TraversalDirection.values) SingleActivator(_arrows[dir]!): MoveSelectionIntent(dir),
    const SingleActivator(LogicalKeyboardKey.enter): const OpenSelectionIntent(),
    const SingleActivator(LogicalKeyboardKey.numpadEnter): const OpenSelectionIntent(),
  };
  for (final meta in const [true, false]) {
    SingleActivator chord(LogicalKeyboardKey key) => SingleActivator(key, meta: meta, control: !meta);
    bindings.addAll({
      chord(LogicalKeyboardKey.keyK): const SearchIntent(),
      chord(LogicalKeyboardKey.keyN): const NewSessionIntent(),
      for (final (i, d) in _digits.indexed) chord(d): OpenAgentIntent(i),
      chord(LogicalKeyboardKey.comma): const SettingsIntent(),
      chord(LogicalKeyboardKey.bracketLeft): const BackIntent(),
      chord(LogicalKeyboardKey.slash): const ShowShortcutsIntent(),
    });
  }
  return bindings;
}

const _arrows = {
  TraversalDirection.up: LogicalKeyboardKey.arrowUp,
  TraversalDirection.down: LogicalKeyboardKey.arrowDown,
  TraversalDirection.left: LogicalKeyboardKey.arrowLeft,
  TraversalDirection.right: LogicalKeyboardKey.arrowRight,
};

/// Whether the platform's look writes the command key as ⌘ (Apple) rather than Ctrl.
bool usesCommandKey(TargetPlatform platform) => platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

/// The key caps that show [shortcut] in the list, for [platform]'s look ([ctrl] is the word for Ctrl).
List<String> shortcutCaps(AppShortcut shortcut, TargetPlatform platform, {required String ctrl}) {
  final mod = usesCommandKey(platform) ? '⌘' : ctrl;
  return switch (shortcut) {
    AppShortcut.search => [mod, 'K'],
    AppShortcut.newSession => [mod, 'N'],
    AppShortcut.agent => [mod, '1–9'],
    AppShortcut.settings => [mod, ','],
    AppShortcut.back => ['Esc'],
    AppShortcut.move => ['↑', '↓', '←', '→'],
    AppShortcut.open => [if (usesCommandKey(platform)) '↩' else 'Enter'],
    AppShortcut.help => [mod, '/'],
  };
}
