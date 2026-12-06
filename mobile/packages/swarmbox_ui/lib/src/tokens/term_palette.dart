import 'package:material_ui/material_ui.dart';

/// A terminal's colours: its default text and background, and the 256 of a program's palette: [ansi16] the theme's
/// sixteen, then xterm's 6×6×6 cube and its 24 greys. Each theme carries the one of its flavour ([of]).
class SbTermPalette extends ThemeExtension<SbTermPalette> {
  const SbTermPalette({required this.fg, required this.bg, required this.ansi16});

  /// The terminal palette of the theme around [context]: Latte's in Latte, Mocha's otherwise.
  static SbTermPalette of(BuildContext context) => Theme.of(context).extension<SbTermPalette>() ?? mochaTermPalette;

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

  @override
  SbTermPalette copyWith({Color? fg, Color? bg, List<Color>? ansi16}) =>
      SbTermPalette(fg: fg ?? this.fg, bg: bg ?? this.bg, ansi16: ansi16 ?? this.ansi16);

  /// A palette is a set of named colours a program chose by index: it switches halfway, never blends.
  @override
  SbTermPalette lerp(SbTermPalette? other, double t) => other == null || t < 0.5 ? this : other;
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

/// The terminal in Latte. The Studio has no light terminal, so it is Catppuccin Latte's own terminal colours, each
/// darkened in its hue until it reads at 4.5:1 on Latte's well (`lattePalette.well`): white is a grey and bright
/// white Latte's text, as a light terminal needs; bright black (dim text, hints) stays lighter, at 3:1.
const SbTermPalette latteTermPalette = SbTermPalette(
  fg: Color(0xFF4C4F69),
  bg: Color(0xFFE6E9EF),
  ansi16: [
    Color(0xFF5C5F77),
    Color(0xFFD00F38),
    Color(0xFF307820),
    Color(0xFF925D13),
    Color(0xFF0D5AF4),
    Color(0xFFBE1D93),
    Color(0xFF12747A),
    Color(0xFF65687D),
    Color(0xFF7C7F93),
    Color(0xFFD00F38),
    Color(0xFF307820),
    Color(0xFF925D13),
    Color(0xFF0D5AF4),
    Color(0xFFBE1D93),
    Color(0xFF12747A),
    Color(0xFF4C4F69),
  ],
);
