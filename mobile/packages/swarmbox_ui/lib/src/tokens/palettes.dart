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
    required this.glass,
    required this.glass2,
    required this.well,
    required this.redBg,
    required this.peachBg,
    required this.peachLine,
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

  /// A faint layer over the surface (the design's quiet surfaces).
  final Color glass;

  /// The quiet button's background (Cancel).
  final Color glass2;

  /// A sunken area (the terminal's well).
  final Color well;

  /// Stop's background: the red, faint.
  final Color redBg;

  /// What waits for you, faint (an approval's band).
  final Color peachBg;
  final Color peachLine;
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
  textDim: Color(0xFF8F92A5),
  accent: Color(0xFFCBA6F7),
  accentBright: Color(0xFFF5C2E7),
  accentDeep: Color(0xFF8839EF),
  accentBg: Color(0x24CBA6F7), // rgba(203, 166, 247, 0.14)
  btn: Color(0xFF8E55D9),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF4ADE80),
  amber: Color(0xFFFBBF24),
  red: Color(0xFFFF6B78),
  peach: Color(0xFFF6A77A),
  cyan: Color(0xFF94E2D5),
  // The design's own layers for Mocha (design.css .t-dark): the Studio has no such tokens.
  glass: Color(0x0AFFFFFF), // rgba(255, 255, 255, 0.04)
  glass2: Color(0x12FFFFFF), // rgba(255, 255, 255, 0.07)
  well: Color(0x52000000), // rgba(0, 0, 0, 0.32)
  redBg: Color(0x1AFF6B78), // rgba(255, 107, 120, 0.10)
  peachBg: Color(0x1AF6A77A), // rgba(246, 167, 122, 0.10)
  peachLine: Color(0x29F6A77A), // rgba(246, 167, 122, 0.16)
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
  textDim: Color(0xFF525464),
  accent: Color(0xFF7431CB),
  accentBright: Color(0xFF7431CB),
  accentDeep: Color(0xFF7287FD),
  accentBg: Color(0x1A8839EF), // rgba(136, 57, 239, 0.10)
  btn: Color(0xFF8839EF),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF2D701E),
  amber: Color(0xFF8A5812),
  red: Color(0xFFB50D31),
  peach: Color(0xFFA14007),
  cyan: Color(0xFF179299),
  glass: Color(0x0D4C4F69), // rgba(76, 79, 105, 0.05)
  glass2: Color(0x144C4F69), // rgba(76, 79, 105, 0.08)
  well: Color(0xFFE6E9EF),
  redBg: Color(0x14D20F39), // rgba(210, 15, 57, 0.08)
  peachBg: Color(0x12FE640B), // rgba(254, 100, 11, 0.07)
  peachLine: Color(0x33FE640B), // rgba(254, 100, 11, 0.20)
);

/// The accents of the Studio's repository groups, by the group's position (`REPO_GROUP_ACCENTS` in the Web Studio's
/// icons.js): the same in every theme, as in the Studio.
const List<Color> groupAccents = [
  Color(0xFFC4B5FD),
  Color(0xFF6EE7B7),
  Color(0xFF8AD7E6),
  Color(0xFFF4A27F),
  Color(0xFFFBBF24),
  Color(0xFFF472B6),
];

/// The accent of the group at [index].
Color groupAccent(int index) => groupAccents[index % groupAccents.length];
