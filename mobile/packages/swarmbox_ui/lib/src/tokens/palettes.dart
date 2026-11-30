import 'dart:ui' show Color;

/// One palette of the Web Studio, by the names of its CSS variables.
///
/// Mocha is the Studio's default theme, value for value
/// (`box/container/web/herdr/public/app/themes.js` and `app.css` `:root`).
/// Latte is its light flavour, as the design specifies it
/// (`mobile/docs/design/design.css`, `.t-light`).
class SbPalette {
  const SbPalette({
    required this.bg,
    required this.surface,
    required this.sheet,
    required this.band,
    required this.surface2,
    required this.surfaceHover,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textMuted,
    required this.textDim,
    required this.accent,
    required this.accentBright,
    required this.accentDeep,
    required this.accentBg,
    required this.btn,
    required this.btnText,
    required this.green,
    required this.amber,
    required this.red,
    required this.peach,
    required this.cyan,
  });

  final Color bg;
  final Color surface;
  final Color sheet;
  final Color band;
  final Color surface2;
  final Color surfaceHover;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textMuted;
  final Color textDim;
  final Color accent;
  final Color accentBright;
  final Color accentDeep;
  final Color accentBg;

  /// `--btn-grad-1`: the design's buttons are flat, so only the first stop.
  final Color btn;
  final Color btnText;
  final Color green;
  final Color amber;
  final Color red;
  final Color peach;
  final Color cyan;
}

/// Catppuccin Mocha, the dark theme.
const SbPalette mochaPalette = SbPalette(
  bg: Color(0xFF11111B),
  surface: Color(0xFF181825),
  sheet: Color(0xFF1A1A28),
  band: Color(0xFF29293E),
  surface2: Color(0xFF1E1E2E),
  surfaceHover: Color(0xFF2A2B3D),
  border: Color(0x24CBA6F7), // rgba(203, 166, 247, 0.14)
  borderStrong: Color(0x57CBA6F7), // rgba(203, 166, 247, 0.34)
  text: Color(0xFFCDD6F4),
  textMuted: Color(0xFFA6ADC8),
  textDim: Color(0xFF6C7086),
  accent: Color(0xFFCBA6F7),
  accentBright: Color(0xFFF5C2E7),
  accentDeep: Color(0xFF8839EF),
  accentBg: Color(0x24CBA6F7), // rgba(203, 166, 247, 0.14)
  btn: Color(0xFF9C6ADE),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF4ADE80),
  amber: Color(0xFFFBBF24),
  red: Color(0xFFFF6B78),
  peach: Color(0xFFF6A77A),
  cyan: Color(0xFF94E2D5),
);

/// Catppuccin Latte, the light theme.
const SbPalette lattePalette = SbPalette(
  bg: Color(0xFFEFF1F5),
  surface: Color(0xFFEFF1F5),
  sheet: Color(0xFFEFF1F5),
  band: Color(0xFFDCE0E8),
  surface2: Color(0xFFE6E9EF),
  surfaceHover: Color(0xFFDCE0E8),
  border: Color(0x1F8839EF), // rgba(136, 57, 239, 0.12)
  borderStrong: Color(0x4D8839EF), // rgba(136, 57, 239, 0.30)
  text: Color(0xFF4C4F69),
  textMuted: Color(0xFF5C5F77),
  textDim: Color(0xFF8C8FA1),
  accent: Color(0xFF8839EF),
  accentBright: Color(0xFF8839EF),
  accentDeep: Color(0xFF7287FD),
  accentBg: Color(0x1A8839EF), // rgba(136, 57, 239, 0.10)
  btn: Color(0xFF8839EF),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF40A02B),
  amber: Color(0xFFDF8E1D),
  red: Color(0xFFD20F39),
  peach: Color(0xFFFE640B),
  cyan: Color(0xFF179299),
);
