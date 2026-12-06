import 'dart:ui' show Brightness;

import '../tokens/families.dart';
import '../tokens/palettes.dart';
import '../tokens/term_palette.dart';

/// The Studio's five theme families (`public/app/themes.js`), in its order. Each has a dark and a light variant, so
/// the phone's dark or light mode always decides which one shows.
enum SbFamily {
  catppuccin('catppuccin', 'Catppuccin'),
  purpleGlow('purple-glow', 'Purple Glow'),
  tokyoNight('tokyo-night', 'Tokyo Night'),
  nord('nord', 'Nord'),
  rosePine('rose-pine', 'Rosé Pine');

  const SbFamily(this.id, this.label);

  /// The family's key, as the Studio and the box's `herdr-web-theme` name it.
  final String id;

  /// The family's name (a name: not translated).
  final String label;

  /// The family called [id] (`tokyo-night`), or null.
  static SbFamily? byId(String? id) => values.where((f) => f.id == id).firstOrNull;

  /// The family's palette in [brightness].
  SbPalette palette(Brightness brightness) => switch ((this, brightness)) {
    (SbFamily.catppuccin, Brightness.dark) => mochaPalette,
    (SbFamily.catppuccin, Brightness.light) => lattePalette,
    (SbFamily.purpleGlow, Brightness.dark) => purpleGlowDarkPalette,
    (SbFamily.purpleGlow, Brightness.light) => purpleGlowLightPalette,
    (SbFamily.tokyoNight, Brightness.dark) => tokyoNightDarkPalette,
    (SbFamily.tokyoNight, Brightness.light) => tokyoNightLightPalette,
    (SbFamily.nord, Brightness.dark) => nordDarkPalette,
    (SbFamily.nord, Brightness.light) => nordLightPalette,
    (SbFamily.rosePine, Brightness.dark) => rosePineDarkPalette,
    (SbFamily.rosePine, Brightness.light) => rosePineLightPalette,
  };

  /// The terminal's colours of the family in [brightness].
  SbTermPalette termPalette(Brightness brightness) => switch ((this, brightness)) {
    (SbFamily.catppuccin, Brightness.dark) => mochaTermPalette,
    (SbFamily.catppuccin, Brightness.light) => latteTermPalette,
    (SbFamily.purpleGlow, Brightness.dark) => purpleGlowDarkTermPalette,
    (SbFamily.purpleGlow, Brightness.light) => purpleGlowLightTermPalette,
    (SbFamily.tokyoNight, Brightness.dark) => tokyoNightDarkTermPalette,
    (SbFamily.tokyoNight, Brightness.light) => tokyoNightLightTermPalette,
    (SbFamily.nord, Brightness.dark) => nordDarkTermPalette,
    (SbFamily.nord, Brightness.light) => nordLightTermPalette,
    (SbFamily.rosePine, Brightness.dark) => rosePineDarkTermPalette,
    (SbFamily.rosePine, Brightness.light) => rosePineLightTermPalette,
  };
}
