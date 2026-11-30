import 'package:material_ui/material_ui.dart';

import '../tokens/palettes.dart';

/// The semantic colours of the app, carried by the theme.
///
/// Widgets read them with `SbColors.of(context)`, never raw hex values.
@immutable
class SbColors extends ThemeExtension<SbColors> {
  const SbColors({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.band,
    required this.separator,
    required this.text,
    required this.textMuted,
    required this.textDim,
    required this.accent,
    required this.accentStrong,
    required this.accentBg,
    required this.success,
    required this.warning,
    required this.danger,
    required this.attention,
  });

  factory SbColors.fromPalette(SbPalette p) => SbColors(
        background: p.bg,
        surface: p.surface,
        surfaceRaised: p.surface2,
        band: p.band,
        separator: p.border,
        text: p.text,
        textMuted: p.textMuted,
        textDim: p.textDim,
        accent: p.accent,
        accentStrong: p.btn,
        accentBg: p.accentBg,
        success: p.green,
        warning: p.amber,
        danger: p.red,
        attention: p.peach,
      );

  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color band;
  final Color separator;
  final Color text;
  final Color textMuted;
  final Color textDim;
  final Color accent;
  final Color accentStrong;
  final Color accentBg;
  final Color success;
  final Color warning;
  final Color danger;
  final Color attention;

  static SbColors of(BuildContext context) =>
      Theme.of(context).extension<SbColors>()!;

  @override
  SbColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceRaised,
    Color? band,
    Color? separator,
    Color? text,
    Color? textMuted,
    Color? textDim,
    Color? accent,
    Color? accentStrong,
    Color? accentBg,
    Color? success,
    Color? warning,
    Color? danger,
    Color? attention,
  }) =>
      SbColors(
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceRaised: surfaceRaised ?? this.surfaceRaised,
        band: band ?? this.band,
        separator: separator ?? this.separator,
        text: text ?? this.text,
        textMuted: textMuted ?? this.textMuted,
        textDim: textDim ?? this.textDim,
        accent: accent ?? this.accent,
        accentStrong: accentStrong ?? this.accentStrong,
        accentBg: accentBg ?? this.accentBg,
        success: success ?? this.success,
        warning: warning ?? this.warning,
        danger: danger ?? this.danger,
        attention: attention ?? this.attention,
      );

  @override
  SbColors lerp(SbColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SbColors(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      band: l(band, other.band),
      separator: l(separator, other.separator),
      text: l(text, other.text),
      textMuted: l(textMuted, other.textMuted),
      textDim: l(textDim, other.textDim),
      accent: l(accent, other.accent),
      accentStrong: l(accentStrong, other.accentStrong),
      accentBg: l(accentBg, other.accentBg),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      danger: l(danger, other.danger),
      attention: l(attention, other.attention),
    );
  }
}
