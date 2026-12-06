import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/palettes.dart';
import '../tokens/term_palette.dart';
import 'sb_colors.dart';
import 'sb_family.dart';

/// The two flavours of the Studio's Catppuccin theme: [SbFamily.catppuccin] dark and light.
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

  /// The system bars over this flavour: light icons on Mocha, dark icons on Latte, so the clock and battery stay
  /// readable; transparent, so the app draws behind them (edge to edge).
  SystemUiOverlayStyle get systemOverlayStyle => SbTheme.overlayStyle(brightness);

  /// The flavour whose brightness is [brightness].
  static SbFlavor of(Brightness brightness) => brightness == Brightness.dark ? SbFlavor.mocha : SbFlavor.latte;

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

  /// The page transitions of each platform: Cupertino's slide (with the edge swipe back) on iOS and macOS, predictive
  /// back on Android, Material's zoom elsewhere.
  static const PageTransitionsTheme pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.fuchsia: ZoomPageTransitionsBuilder(),
      TargetPlatform.linux: ZoomPageTransitionsBuilder(),
      TargetPlatform.windows: ZoomPageTransitionsBuilder(),
    },
  );

  static ThemeData dark() => of(SbFlavor.mocha);

  static ThemeData light() => of(SbFlavor.latte);

  static ThemeData of(SbFlavor flavor) => family(SbFamily.catppuccin, flavor.brightness);

  /// The system bars over a theme of [brightness]: light icons on a dark one, dark icons on a light one, so the clock
  /// and battery stay readable; transparent, so the app draws behind them (edge to edge).
  static SystemUiOverlayStyle overlayStyle(Brightness brightness) =>
      (brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: const Color(0x00000000),
        systemNavigationBarContrastEnforced: false,
      );

  /// The theme of [f]'s variant in [brightness]: its colours, its terminal, its system bars.
  static ThemeData family(SbFamily f, Brightness brightness) {
    final p = f.palette(brightness);
    final colors = SbColors.fromPalette(p);
    final other = brightness == Brightness.dark ? Brightness.light : Brightness.dark;
    final scheme = ColorScheme(
      brightness: brightness,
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
      // A snackbar is the inverse surface (the text colour): its action (Undo) takes the other flavour's accent, made
      // for that background.
      inversePrimary: f.palette(other).accent,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      // A package font is named `packages/<package>/<family>` outside a TextStyle.
      fontFamily: 'packages/$fontPackage/$sansFamily',
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      dividerColor: p.border,
      extensions: [colors, f.termPalette(brightness)],
      // A pushed screen moves as the platform's do: on iOS it slides and follows the edge swipe back; on Android it
      // follows the predictive back gesture (with enableOnBackInvokedCallback in the manifest).
      pageTransitionsTheme: pageTransitions,
      appBarTheme: AppBarTheme(systemOverlayStyle: overlayStyle(brightness)),
      // The sheets of core/platform/adaptive.dart: the surface, the design's 24 top radius, a handle on the dim text.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        modalBackgroundColor: p.surface,
        surfaceTintColor: const Color(0x00000000),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        dragHandleColor: p.textDim.withValues(alpha: 0.35),
        dragHandleSize: const Size(36, 4),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface2,
        surfaceTintColor: const Color(0x00000000),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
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
