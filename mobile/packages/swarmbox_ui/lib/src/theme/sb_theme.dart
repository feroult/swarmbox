import 'package:material_ui/material_ui.dart';

import '../tokens/palettes.dart';
import '../tokens/term_palette.dart';
import 'sb_colors.dart';

/// The two flavours of the Studio's Catppuccin theme.
enum SbFlavor {
  mocha,
  latte;

  SbPalette get palette => switch (this) {
    SbFlavor.mocha => mochaPalette,
    SbFlavor.latte => lattePalette,
  };

  Brightness get brightness => switch (this) {
    SbFlavor.mocha => Brightness.dark,
    SbFlavor.latte => Brightness.light,
  };

  /// The flavour's name, as Catppuccin calls it (a name: not translated).
  String get label => switch (this) {
    SbFlavor.mocha => 'Mocha',
    SbFlavor.latte => 'Latte',
  };

  /// The terminal's colours in this flavour.
  SbTermPalette get termPalette => switch (this) {
    SbFlavor.mocha => mochaTermPalette,
    SbFlavor.latte => latteTermPalette,
  };

  SbFlavor get other => switch (this) {
    SbFlavor.mocha => SbFlavor.latte,
    SbFlavor.latte => SbFlavor.mocha,
  };
}

/// Builds the Material themes from the palettes.
abstract final class SbTheme {
  /// The bundled sans family: what is said (prose, buttons, titles). It is
  /// the themes' default font on every platform, as in the design.
  static const String sansFamily = 'Inter';

  /// The bundled monospace family: the chrome (names, states, commands,
  /// labels).
  static const String monoFamily = 'JetBrains Mono';

  /// The package that bundles both families; pass it with the family to a
  /// `TextStyle` (or use [sans] and [mono]).
  static const String fontPackage = 'swarmbox_ui';

  /// An Inter text style.
  static TextStyle sans({double? fontSize, double? height, FontWeight? fontWeight, Color? color}) => TextStyle(
    fontFamily: sansFamily,
    package: fontPackage,
    fontSize: fontSize,
    height: height,
    fontWeight: fontWeight,
    color: color,
  );

  /// A JetBrains Mono text style.
  static TextStyle mono({double? fontSize, double? height, FontWeight? fontWeight, Color? color}) => TextStyle(
    fontFamily: monoFamily,
    package: fontPackage,
    fontSize: fontSize,
    height: height,
    fontWeight: fontWeight,
    color: color,
  );

  static ThemeData dark() => of(SbFlavor.mocha);

  static ThemeData light() => of(SbFlavor.latte);

  static ThemeData of(SbFlavor flavor) {
    final p = flavor.palette;
    final colors = SbColors.fromPalette(p);
    final scheme = ColorScheme(
      brightness: flavor.brightness,
      primary: p.btn,
      onPrimary: p.btnText,
      secondary: p.accent,
      onSecondary: p.bg,
      error: p.red,
      onError: p.bg,
      surface: p.bg,
      onSurface: p.text,
      onSurfaceVariant: p.textMuted,
      surfaceContainerLowest: p.bg,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.surface2,
      surfaceContainerHigh: p.surfaceHover,
      surfaceContainerHighest: p.band,
      outline: p.borderStrong,
      outlineVariant: p.border,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: flavor.brightness,
      // A package font is named `packages/<package>/<family>` outside a TextStyle.
      fontFamily: 'packages/$fontPackage/$sansFamily',
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      dividerColor: p.border,
      extensions: [colors, flavor.termPalette],
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.btn,
          foregroundColor: p.btnText,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: sans(fontSize: 15, fontWeight: FontWeight.w600), // a button's own style names its family
        ),
      ),
    );
  }
}
