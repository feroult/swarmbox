import 'dart:ui' show Color;

/// A terminal's colours: its default text and background, and the 256 of a program's palette: [ansi16] the theme's
/// sixteen, then xterm's 6×6×6 cube and its 24 greys.
class SbTermPalette {
  const SbTermPalette({required this.fg, required this.bg, required this.ansi16});

  /// The text in no colour.
  final Color fg;

  /// The background in no colour.
  final Color bg;

  /// Black, red, green, yellow, blue, magenta, cyan, white, then their bright ones.
  final List<Color> ansi16;

  static const _cube = [0, 95, 135, 175, 215, 255];

  /// The colour of palette index [i] (0 to 255).
  Color index(int i) {
    if (i < 16) return ansi16[i.clamp(0, 15)];
    if (i < 232) {
      final n = i - 16;
      return Color.fromARGB(255, _cube[n ~/ 36], _cube[(n ~/ 6) % 6], _cube[n % 6]);
    }
    final v = 8 + 10 * (i.clamp(232, 255) - 232);
    return Color.fromARGB(255, v, v, v);
  }
}

/// The Studio's terminal in Mocha, its default theme: value for value its xterm's colours
/// (`box/container/web/herdr/themes.mjs`, catppuccin `ansi16`, `termFg`).
const SbTermPalette mochaTermPalette = SbTermPalette(
  fg: Color(0xFFCDD6F4),
  bg: Color(0xFF11111B),
  ansi16: [
    Color(0xFF45475A),
    Color(0xFFF38BA8),
    Color(0xFFA6E3A1),
    Color(0xFFF9E2AF),
    Color(0xFF89B4FA),
    Color(0xFFF5C2E7),
    Color(0xFF94E2D5),
    Color(0xFFBAC2DE),
    Color(0xFF585B70),
    Color(0xFFF38BA8),
    Color(0xFFA6E3A1),
    Color(0xFFF9E2AF),
    Color(0xFF89B4FA),
    Color(0xFFF5C2E7),
    Color(0xFF94E2D5),
    Color(0xFFCDD6F4),
  ],
);
