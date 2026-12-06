import 'dart:ui' show Color;

import 'palettes.dart';
import 'term_palette.dart';

// The Studio's other four theme families (public/app/themes.js, themes.mjs), each in a dark and a light variant so the
// phone's dark or light mode always wins (Catppuccin's are Mocha and Latte, in palettes.dart and term_palette.dart).
//
// Dark: the Studio's own values, with Mocha's signal colours (app.css :root) and the design's layers (design.css
// .t-dark), as Mocha has them; a value that read under 4.5:1 on one of the family's surfaces is lightened in its hue
// until it does (WCAG AA). Light: the Studio has none, so each is the family's own light flavour where it has one
// (Tokyo Night Day, Nord's Snow Storm, Rosé Pine Dawn; Purple Glow's is derived from its dark one), every text and
// signal colour darkened in its hue until it reads at 4.5:1 on every surface, and the terminal's sixteen until they
// read at 4.5:1 on its well (bright black, dim text, 3:1), as Latte's.

/// Purple Glow, dark.
const SbPalette purpleGlowDarkPalette = SbPalette(
  bg: Color(0xFF0C0B10),
  surface: Color(0xFF12101A),
  sheet: Color(0xFF15121D),
  band: Color(0xFF27222F),
  surface2: Color(0xFF1B1726),
  surfaceHover: Color(0xFF241E33),
  border: Color(0x21A78BFA), // rgba(167, 139, 250, 0.13)
  borderStrong: Color(0x57A78BFA), // rgba(167, 139, 250, 0.34)
  text: Color(0xFFF4F4F5),
  textMuted: Color(0xFFA1A1AA),
  textDim: Color(0xFF8C8C94),
  accent: Color(0xFFA78BFA),
  accentBright: Color(0xFFC4B5FD),
  accentDeep: Color(0xFF6D28D9),
  accentBg: Color(0x24A78BFA), // rgba(167, 139, 250, 0.14)
  btn: Color(0xFF7C3AED),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF4ADE80),
  amber: Color(0xFFFBBF24),
  red: Color(0xFFFF6B78),
  peach: Color(0xFFF6A77A),
  cyan: Color(0xFF5EB5C9),
  glass: Color(0x0AFFFFFF), // rgba(255, 255, 255, 0.04)
  glass2: Color(0x12FFFFFF), // rgba(255, 255, 255, 0.07)
  well: Color(0x52000000), // rgba(0, 0, 0, 0.32)
  redBg: Color(0x1AFF6B78), // rgba(255, 107, 120, 0.1)
  peachBg: Color(0x1AF6A77A), // rgba(246, 167, 122, 0.1)
  peachLine: Color(0x29F6A77A), // rgba(246, 167, 122, 0.16)
);

/// Purple Glow, light.
const SbPalette purpleGlowLightPalette = SbPalette(
  bg: Color(0xFFFAF9FC),
  surface: Color(0xFFFAF9FC),
  sheet: Color(0xFFFAF9FC),
  band: Color(0xFFECE8F5),
  surface2: Color(0xFFF3F1F8),
  surfaceHover: Color(0xFFECE8F5),
  border: Color(0x1F6D28D9), // rgba(109, 40, 217, 0.12)
  borderStrong: Color(0x4D6D28D9), // rgba(109, 40, 217, 0.3)
  text: Color(0xFF18161F),
  textMuted: Color(0xFF3F3D48),
  textDim: Color(0xFF5A5766),
  accent: Color(0xFF6D28D9),
  accentBright: Color(0xFF7C3AED),
  accentDeep: Color(0xFF8B5CF6),
  accentBg: Color(0x1A6D28D9), // rgba(109, 40, 217, 0.1)
  btn: Color(0xFF6D28D9),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF1B7943),
  amber: Color(0xFF975C07),
  red: Color(0xFFC62435),
  peach: Color(0xFFAB4C19),
  cyan: Color(0xFF0E7490),
  glass: Color(0x0D18161F), // rgba(24, 22, 31, 0.05)
  glass2: Color(0x1418161F), // rgba(24, 22, 31, 0.08)
  well: Color(0xFFF3F1F8),
  redBg: Color(0x14D92D3F), // rgba(217, 45, 63, 0.08)
  peachBg: Color(0x12B4501A), // rgba(180, 80, 26, 0.07)
  peachLine: Color(0x33B4501A), // rgba(180, 80, 26, 0.2)
);

/// Purple Glow's terminal, dark: the Studio's xterm colours (themes.mjs).
const SbTermPalette purpleGlowDarkTermPalette = SbTermPalette(
  fg: Color(0xFFD4D4D8),
  bg: Color(0xFF0C0B10),
  ansi16: [
    Color(0xFF1C1A24),
    Color(0xFFE5484D),
    Color(0xFF3DBA7A),
    Color(0xFFD9A441),
    Color(0xFF8B5CF6),
    Color(0xFFD946EF),
    Color(0xFF5EB5C9),
    Color(0xFFD4D4D8),
    Color(0xFF71717A),
    Color(0xFFFF6B78),
    Color(0xFF4ADE80),
    Color(0xFFFBBF24),
    Color(0xFFA78BFA),
    Color(0xFFE879F9),
    Color(0xFF8AD7E6),
    Color(0xFFFAFAFA),
  ],
);

/// Purple Glow's terminal, light, on the light variant's well.
const SbTermPalette purpleGlowLightTermPalette = SbTermPalette(
  fg: Color(0xFF18161F),
  bg: Color(0xFFF3F1F8),
  ansi16: [
    Color(0xFF3F3D48),
    Color(0xFFD61E24),
    Color(0xFF297D52),
    Color(0xFF8D661C),
    Color(0xFF7D49F5),
    Color(0xFFBA12D4),
    Color(0xFF2E7889),
    Color(0xFF6E6A80),
    Color(0xFF8B8B93),
    Color(0xFFD61E24),
    Color(0xFF297D52),
    Color(0xFF8D661C),
    Color(0xFF7D49F5),
    Color(0xFFBA12D4),
    Color(0xFF2E7889),
    Color(0xFF18161F),
  ],
);

/// Tokyo Night, dark.
const SbPalette tokyoNightDarkPalette = SbPalette(
  bg: Color(0xFF16161E),
  surface: Color(0xFF1A1B26),
  sheet: Color(0xFF1D1F2C),
  band: Color(0xFF282D42),
  surface2: Color(0xFF24283B),
  surfaceHover: Color(0xFF2F3549),
  border: Color(0x267AA2F7), // rgba(122, 162, 247, 0.15)
  borderStrong: Color(0x5C7AA2F7), // rgba(122, 162, 247, 0.36)
  text: Color(0xFFC0CAF5),
  textMuted: Color(0xFF9AA5CE),
  textDim: Color(0xFF969EBE),
  accent: Color(0xFF7AA2F7),
  accentBright: Color(0xFFBB9AF7),
  accentDeep: Color(0xFF3D59A1),
  accentBg: Color(0x247AA2F7), // rgba(122, 162, 247, 0.14)
  btn: Color(0xFF406DDB),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF4ADE80),
  amber: Color(0xFFFBBF24),
  red: Color(0xFFFF707D),
  peach: Color(0xFFF6A77A),
  cyan: Color(0xFF7DCFFF),
  glass: Color(0x0AFFFFFF), // rgba(255, 255, 255, 0.04)
  glass2: Color(0x12FFFFFF), // rgba(255, 255, 255, 0.07)
  well: Color(0x52000000), // rgba(0, 0, 0, 0.32)
  redBg: Color(0x1AFF6B78), // rgba(255, 107, 120, 0.1)
  peachBg: Color(0x1AF6A77A), // rgba(246, 167, 122, 0.1)
  peachLine: Color(0x29F6A77A), // rgba(246, 167, 122, 0.16)
);

/// Tokyo Night, light.
const SbPalette tokyoNightLightPalette = SbPalette(
  bg: Color(0xFFE1E2E7),
  surface: Color(0xFFE1E2E7),
  sheet: Color(0xFFE1E2E7),
  band: Color(0xFFD0D5E3),
  surface2: Color(0xFFE9E9ED),
  surfaceHover: Color(0xFFD6D9E4),
  border: Color(0x242E7DE9), // rgba(46, 125, 233, 0.14)
  borderStrong: Color(0x572E7DE9), // rgba(46, 125, 233, 0.34)
  text: Color(0xFF3258AF),
  textMuted: Color(0xFF4B5991),
  textDim: Color(0xFF525A80),
  accent: Color(0xFF1359B7),
  accentBright: Color(0xFF761BEC),
  accentDeep: Color(0xFF2E7DE9),
  accentBg: Color(0x1A2E7DE9), // rgba(46, 125, 233, 0.1)
  btn: Color(0xFF1E73E7),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF4B6431),
  amber: Color(0xFF715832),
  red: Color(0xFFB8093C),
  peach: Color(0xFF8D4900),
  cyan: Color(0xFF007197),
  glass: Color(0x0D3760BF), // rgba(55, 96, 191, 0.05)
  glass2: Color(0x143760BF), // rgba(55, 96, 191, 0.08)
  well: Color(0xFFE9E9ED),
  redBg: Color(0x14F52A65), // rgba(245, 42, 101, 0.08)
  peachBg: Color(0x12B15C00), // rgba(177, 92, 0, 0.07)
  peachLine: Color(0x33B15C00), // rgba(177, 92, 0, 0.2)
);

/// Tokyo Night's terminal, dark: the Studio's xterm colours (themes.mjs).
const SbTermPalette tokyoNightDarkTermPalette = SbTermPalette(
  fg: Color(0xFFC0CAF5),
  bg: Color(0xFF16161E),
  ansi16: [
    Color(0xFF15161E),
    Color(0xFFF7768E),
    Color(0xFF9ECE6A),
    Color(0xFFE0AF68),
    Color(0xFF7AA2F7),
    Color(0xFFBB9AF7),
    Color(0xFF7DCFFF),
    Color(0xFFA9B1D6),
    Color(0xFF414868),
    Color(0xFFF7768E),
    Color(0xFF9ECE6A),
    Color(0xFFE0AF68),
    Color(0xFF7AA2F7),
    Color(0xFFBB9AF7),
    Color(0xFF7DCFFF),
    Color(0xFFC0CAF5),
  ],
);

/// Tokyo Night's terminal, light, on the light variant's well.
const SbTermPalette tokyoNightLightTermPalette = SbTermPalette(
  fg: Color(0xFF3258AF),
  bg: Color(0xFFE9E9ED),
  ansi16: [
    Color(0xFF343B58),
    Color(0xFFD00A43),
    Color(0xFF557237),
    Color(0xFF816439),
    Color(0xFF1665D1),
    Color(0xFF8738EF),
    Color(0xFF007197),
    Color(0xFF5466A8),
    Color(0xFF7D84AB),
    Color(0xFFD00A43),
    Color(0xFF557237),
    Color(0xFF816439),
    Color(0xFF1665D1),
    Color(0xFF8738EF),
    Color(0xFF007197),
    Color(0xFF3760BF),
  ],
);

/// Nord, dark.
const SbPalette nordDarkPalette = SbPalette(
  bg: Color(0xFF242933),
  surface: Color(0xFF2E3440),
  sheet: Color(0xFF313846),
  band: Color(0xFF3E4759),
  surface2: Color(0xFF3B4252),
  surfaceHover: Color(0xFF434C5E),
  border: Color(0x2988C0D0), // rgba(136, 192, 208, 0.16)
  borderStrong: Color(0x6188C0D0), // rgba(136, 192, 208, 0.38)
  text: Color(0xFFECEFF4),
  textMuted: Color(0xFFD8DEE9),
  textDim: Color(0xFFB3BCCA),
  accent: Color(0xFF95C7D5),
  accentBright: Color(0xFFA8CCCB),
  accentDeep: Color(0xFF5E81AC),
  accentBg: Color(0x1A88C0D0), // rgba(136, 192, 208, 0.1)
  btn: Color(0xFF437B8D),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF4ADE80),
  amber: Color(0xFFFBBF24),
  red: Color(0xFFFFA3AB),
  peach: Color(0xFFF7AD84),
  cyan: Color(0xFF88C0D0),
  glass: Color(0x0AFFFFFF), // rgba(255, 255, 255, 0.04)
  glass2: Color(0x12FFFFFF), // rgba(255, 255, 255, 0.07)
  well: Color(0x52000000), // rgba(0, 0, 0, 0.32)
  redBg: Color(0x1AFF6B78), // rgba(255, 107, 120, 0.1)
  peachBg: Color(0x1AF6A77A), // rgba(246, 167, 122, 0.1)
  peachLine: Color(0x29F6A77A), // rgba(246, 167, 122, 0.16)
);

/// Nord, light.
const SbPalette nordLightPalette = SbPalette(
  bg: Color(0xFFECEFF4),
  surface: Color(0xFFECEFF4),
  sheet: Color(0xFFECEFF4),
  band: Color(0xFFD8DEE9),
  surface2: Color(0xFFE5E9F0),
  surfaceHover: Color(0xFFDDE2EB),
  border: Color(0x295E81AC), // rgba(94, 129, 172, 0.16)
  borderStrong: Color(0x615E81AC), // rgba(94, 129, 172, 0.38)
  text: Color(0xFF2E3440),
  textMuted: Color(0xFF3B4252),
  textDim: Color(0xFF4C566A),
  accent: Color(0xFF476489),
  accentBright: Color(0xFF476489),
  accentDeep: Color(0xFF81A1C1),
  accentBg: Color(0x1A5E81AC), // rgba(94, 129, 172, 0.1)
  btn: Color(0xFF5579A5),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF50693B),
  amber: Color(0xFF7D5B16),
  red: Color(0xFFA3424B),
  peach: Color(0xFF994B32),
  cyan: Color(0xFF88C0D0),
  glass: Color(0x0D2E3440), // rgba(46, 52, 64, 0.05)
  glass2: Color(0x142E3440), // rgba(46, 52, 64, 0.08)
  well: Color(0xFFE5E9F0),
  redBg: Color(0x14BF616A), // rgba(191, 97, 106, 0.08)
  peachBg: Color(0x14D08770), // rgba(208, 135, 112, 0.08)
  peachLine: Color(0x38D08770), // rgba(208, 135, 112, 0.22)
);

/// Nord's terminal, dark: the Studio's xterm colours (themes.mjs).
const SbTermPalette nordDarkTermPalette = SbTermPalette(
  fg: Color(0xFFECEFF4),
  bg: Color(0xFF242933),
  ansi16: [
    Color(0xFF3B4252),
    Color(0xFFBF616A),
    Color(0xFFA3BE8C),
    Color(0xFFEBCB8B),
    Color(0xFF81A1C1),
    Color(0xFFB48EAD),
    Color(0xFF88C0D0),
    Color(0xFFE5E9F0),
    Color(0xFF4C566A),
    Color(0xFFBF616A),
    Color(0xFFA3BE8C),
    Color(0xFFEBCB8B),
    Color(0xFF81A1C1),
    Color(0xFFB48EAD),
    Color(0xFF8FBCBB),
    Color(0xFFECEFF4),
  ],
);

/// Nord's terminal, light, on the light variant's well.
const SbTermPalette nordLightTermPalette = SbTermPalette(
  fg: Color(0xFF2E3440),
  bg: Color(0xFFE5E9F0),
  ansi16: [
    Color(0xFF3B4252),
    Color(0xFFAE4750),
    Color(0xFF556F3F),
    Color(0xFF866117),
    Color(0xFF4B6A91),
    Color(0xFF875A7F),
    Color(0xFF337082),
    Color(0xFF5D6982),
    Color(0xFF78859F),
    Color(0xFFAE4750),
    Color(0xFF556F3F),
    Color(0xFF866117),
    Color(0xFF4B6A91),
    Color(0xFF875A7F),
    Color(0xFF436F6E),
    Color(0xFF2E3440),
  ],
);

/// Rosé Pine, dark.
const SbPalette rosePineDarkPalette = SbPalette(
  bg: Color(0xFF191724),
  surface: Color(0xFF1F1D2E),
  sheet: Color(0xFF221F32),
  band: Color(0xFF2E2A45),
  surface2: Color(0xFF26233A),
  surfaceHover: Color(0xFF312C49),
  border: Color(0x26C4A7E7), // rgba(196, 167, 231, 0.15)
  borderStrong: Color(0x5CC4A7E7), // rgba(196, 167, 231, 0.36)
  text: Color(0xFFE0DEF4),
  textMuted: Color(0xFFA6A3BB),
  textDim: Color(0xFFA09EB2),
  accent: Color(0xFFC4A7E7),
  accentBright: Color(0xFFEBBCBA),
  accentDeep: Color(0xFF907AA9),
  accentBg: Color(0x24C4A7E7), // rgba(196, 167, 231, 0.14)
  btn: Color(0xFF8861B8),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF4ADE80),
  amber: Color(0xFFFBBF24),
  red: Color(0xFFFF6B78),
  peach: Color(0xFFF6A77A),
  cyan: Color(0xFFEBBCBA),
  glass: Color(0x0AFFFFFF), // rgba(255, 255, 255, 0.04)
  glass2: Color(0x12FFFFFF), // rgba(255, 255, 255, 0.07)
  well: Color(0x52000000), // rgba(0, 0, 0, 0.32)
  redBg: Color(0x1AFF6B78), // rgba(255, 107, 120, 0.1)
  peachBg: Color(0x1AF6A77A), // rgba(246, 167, 122, 0.1)
  peachLine: Color(0x29F6A77A), // rgba(246, 167, 122, 0.16)
);

/// Rosé Pine, light.
const SbPalette rosePineLightPalette = SbPalette(
  bg: Color(0xFFFAF4ED),
  surface: Color(0xFFFAF4ED),
  sheet: Color(0xFFFFFAF3),
  band: Color(0xFFF2E9E1),
  surface2: Color(0xFFFFFAF3),
  surfaceHover: Color(0xFFF4EDE8),
  border: Color(0x29907AA9), // rgba(144, 122, 169, 0.16)
  borderStrong: Color(0x61907AA9), // rgba(144, 122, 169, 0.38)
  text: Color(0xFF575279),
  textMuted: Color(0xFF6A6683),
  textDim: Color(0xFF6C667B),
  accent: Color(0xFF785F93),
  accentBright: Color(0xFFBA403A),
  accentDeep: Color(0xFF286983),
  accentBg: Color(0x1F907AA9), // rgba(144, 122, 169, 0.12)
  btn: Color(0xFF846CA0),
  btnText: Color(0xFFFFFFFF),
  green: Color(0xFF286983),
  amber: Color(0xFF975D10),
  red: Color(0xFFA44F67),
  peach: Color(0xFFBA403A),
  cyan: Color(0xFF56949F),
  glass: Color(0x0D575279), // rgba(87, 82, 121, 0.05)
  glass2: Color(0x14575279), // rgba(87, 82, 121, 0.08)
  well: Color(0xFFF2E9E1),
  redBg: Color(0x14B4637A), // rgba(180, 99, 122, 0.08)
  peachBg: Color(0x14D7827E), // rgba(215, 130, 126, 0.08)
  peachLine: Color(0x38D7827E), // rgba(215, 130, 126, 0.22)
);

/// Rosé Pine's terminal, dark: the Studio's xterm colours (themes.mjs).
const SbTermPalette rosePineDarkTermPalette = SbTermPalette(
  fg: Color(0xFFE0DEF4),
  bg: Color(0xFF191724),
  ansi16: [
    Color(0xFF26233A),
    Color(0xFFEB6F92),
    Color(0xFF31748F),
    Color(0xFFF6C177),
    Color(0xFF9CCFD8),
    Color(0xFFC4A7E7),
    Color(0xFFEBBCBA),
    Color(0xFFE0DEF4),
    Color(0xFF6E6A86),
    Color(0xFFEB6F92),
    Color(0xFF31748F),
    Color(0xFFF6C177),
    Color(0xFF9CCFD8),
    Color(0xFFC4A7E7),
    Color(0xFFEBBCBA),
    Color(0xFFE0DEF4),
  ],
);

/// Rosé Pine's terminal, light, on the light variant's well.
const SbTermPalette rosePineLightTermPalette = SbTermPalette(
  fg: Color(0xFF575279),
  bg: Color(0xFFF2E9E1),
  ansi16: [
    Color(0xFF575279),
    Color(0xFFA44F67),
    Color(0xFF286983),
    Color(0xFF975D10),
    Color(0xFF417179),
    Color(0xFF785F93),
    Color(0xFFBA403A),
    Color(0xFF6A6683),
    Color(0xFF898498),
    Color(0xFFA44F67),
    Color(0xFF286983),
    Color(0xFF975D10),
    Color(0xFF417179),
    Color(0xFF785F93),
    Color(0xFFBA403A),
    Color(0xFF575279),
  ],
);
