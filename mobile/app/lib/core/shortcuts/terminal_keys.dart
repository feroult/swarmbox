import 'package:flutter/services.dart';

/// What a hardware key typed in the full-screen terminal sends to the tab, in the box's key words (`{Esc}`, `{Up}`,
/// `{C-c}`, the `swarmbox-tabs` KEYS), or null when the key is not the terminal's: the app (a ⌘ shortcut) or the
/// line field (editing what is typed there) takes it.
///
/// The terminal is a terminal (mobile plan M30, "the terminal receives raw keys"): Esc, Tab and the Ctrl chords always
/// go to the program, never to the app (Esc is not Back there, Ctrl+K is not search). ⌘ (Meta) stays the app's, as in
/// the iPad's terminal apps. The arrows, Return, Backspace and the page keys go to the program too, unless the line
/// field has the focus and something typed in it, which they then edit. With the focus outside the field (the screen
/// itself, or a phone on its side, where there is no field), every character goes straight to the program.
///
/// [inField]: the line field has the focus; [lineEmpty]: nothing is typed in it.
String? terminalKeysFor(
  KeyEvent event,
  Set<LogicalKeyboardKey> pressed, {
  required bool inField,
  required bool lineEmpty,
}) {
  if (event is KeyUpEvent) return null;
  bool held(LogicalKeyboardKey a, LogicalKeyboardKey b) => pressed.contains(a) || pressed.contains(b);
  if (held(LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.metaRight)) return null;
  final key = event.logicalKey;
  final ctrl = held(LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.controlRight);
  final shift = held(LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.shiftRight);

  // Always the program's.
  if (ctrl) {
    final letter = _letters[key];
    return letter == null ? null : '{C-$letter}';
  }
  if (key == LogicalKeyboardKey.escape) return '{Esc}';
  if (key == LogicalKeyboardKey.tab) return shift ? '{BTab}' : '{Tab}';
  final f = _functionKeys[key];
  if (f != null) return '{$f}';

  // The field's while it holds a line being typed.
  if (inField && !lineEmpty) return null;
  final named = _named[key];
  if (named != null) {
    // Return in the field runs its line (an empty one is a bare Enter there): the field's own.
    if (inField && key == LogicalKeyboardKey.enter) return null;
    return '{$named}';
  }
  if (inField) return null; // a character: the field types it
  final char = event.character;
  if (char == null || char.isEmpty || char.runes.any((r) => r < 0x20 || r == 0x7f)) return null;
  // A literal brace is doubled ({{ }}), so the box never reads a typed {Up} as a key.
  return char.replaceAll('{', '{{').replaceAll('}', '}}');
}

final _named = <LogicalKeyboardKey, String>{
  LogicalKeyboardKey.enter: 'Enter',
  LogicalKeyboardKey.numpadEnter: 'Enter',
  LogicalKeyboardKey.backspace: 'BSpace',
  LogicalKeyboardKey.delete: 'Delete',
  LogicalKeyboardKey.arrowUp: 'Up',
  LogicalKeyboardKey.arrowDown: 'Down',
  LogicalKeyboardKey.arrowLeft: 'Left',
  LogicalKeyboardKey.arrowRight: 'Right',
  LogicalKeyboardKey.home: 'Home',
  LogicalKeyboardKey.end: 'End',
  LogicalKeyboardKey.pageUp: 'PgUp',
  LogicalKeyboardKey.pageDown: 'PgDn',
};

final _functionKeys = <LogicalKeyboardKey, String>{
  LogicalKeyboardKey.f1: 'F1',
  LogicalKeyboardKey.f2: 'F2',
  LogicalKeyboardKey.f3: 'F3',
  LogicalKeyboardKey.f4: 'F4',
  LogicalKeyboardKey.f5: 'F5',
  LogicalKeyboardKey.f6: 'F6',
  LogicalKeyboardKey.f7: 'F7',
  LogicalKeyboardKey.f8: 'F8',
  LogicalKeyboardKey.f9: 'F9',
  LogicalKeyboardKey.f10: 'F10',
  LogicalKeyboardKey.f11: 'F11',
  LogicalKeyboardKey.f12: 'F12',
};

final _letters = <LogicalKeyboardKey, String>{
  for (final (i, k) in const [
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyB,
    LogicalKeyboardKey.keyC,
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.keyE,
    LogicalKeyboardKey.keyF,
    LogicalKeyboardKey.keyG,
    LogicalKeyboardKey.keyH,
    LogicalKeyboardKey.keyI,
    LogicalKeyboardKey.keyJ,
    LogicalKeyboardKey.keyK,
    LogicalKeyboardKey.keyL,
    LogicalKeyboardKey.keyM,
    LogicalKeyboardKey.keyN,
    LogicalKeyboardKey.keyO,
    LogicalKeyboardKey.keyP,
    LogicalKeyboardKey.keyQ,
    LogicalKeyboardKey.keyR,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyT,
    LogicalKeyboardKey.keyU,
    LogicalKeyboardKey.keyV,
    LogicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyX,
    LogicalKeyboardKey.keyY,
    LogicalKeyboardKey.keyZ,
  ].indexed)
    k: String.fromCharCode(0x61 + i),
};
