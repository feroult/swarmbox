import 'package:material_ui/material_ui.dart';

import '../tokens/palettes.dart';

/// The semantic colours of the app, carried by the theme (05-design-system: semantic roles, never raw colours in
/// widgets). Widgets read them with `SbColors.of(context)`.
@immutable
class SbColors extends ThemeExtension<SbColors> {
  const SbColors({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceHover,
    required this.band,
    required this.separator,
    required this.separatorStrong,
    required this.text,
    required this.textMuted,
    required this.textDim,
    required this.accent,
    required this.accentBright,
    required this.accentStrong,
    required this.onAccentStrong,
    required this.accentBg,
    required this.quiet,
    required this.sunken,
    required this.success,
    required this.warning,
    required this.danger,
    required this.dangerBg,
    required this.attention,
    required this.attentionBg,
  });

  /// The stage of a picture shown full screen, in both flavours (as Photos shows one): black.
  static const Color stage = Color(0xFF000000);

  /// Text and icons over [stage].
  static const Color onStage = Color(0xFFFFFFFF);

  factory SbColors.fromPalette(SbPalette p) => SbColors(
    background: p.bg,
    surface: p.surface,
    surfaceRaised: p.surface2,
    surfaceHover: p.surfaceHover,
    band: p.band,
    separator: p.border,
    separatorStrong: p.borderStrong,
    text: p.text,
    textMuted: p.textMuted,
    textDim: p.textDim,
    accent: p.accent,
    accentBright: p.accentBright,
    accentStrong: p.btn,
    onAccentStrong: p.btnText,
    accentBg: p.accentBg,
    quiet: p.glass2,
    sunken: p.well,
    success: p.green,
    warning: p.amber,
    danger: p.red,
    dangerBg: p.redBg,
    attention: p.peach,
    attentionBg: p.peachBg,
  );

  /// The screen.
  final Color background;

  /// A sheet over the screen.
  final Color surface;

  /// Cards, the capsule, the decision block (the design's surface-2).
  final Color surfaceRaised;

  /// A pressed or hovered surface; your own bubble.
  final Color surfaceHover;

  /// What is selected.
  final Color band;

  /// Hairlines, only where they separate.
  final Color separator;

  /// A stronger hairline.
  final Color separatorStrong;

  /// Text that matters.
  final Color text;

  /// Secondary text.
  final Color textMuted;

  /// Meta, labels, the idle state.
  final Color textDim;

  /// The sysop's identity, focus, a pointed agent.
  final Color accent;

  /// Working, the target chip's text.
  final Color accentBright;

  /// The primary button (Allow, Speak).
  final Color accentStrong;

  /// Text on the primary button.
  final Color onAccentStrong;

  /// The target chip, a pointed row.
  final Color accentBg;

  /// The quiet button (Cancel).
  final Color quiet;

  /// A sunken area (the terminal's well).
  final Color sunken;

  /// Done, fine.
  final Color success;

  /// Blocked, dirty.
  final Color warning;

  /// Risk, errors, Stop.
  final Color danger;

  /// Stop's background.
  final Color dangerBg;

  /// What waits for you.
  final Color attention;

  /// What waits for you, faint.
  final Color attentionBg;

  static SbColors of(BuildContext context) => Theme.of(context).extension<SbColors>()!;

  @override
  SbColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceRaised,
    Color? surfaceHover,
    Color? band,
    Color? separator,
    Color? separatorStrong,
    Color? text,
    Color? textMuted,
    Color? textDim,
    Color? accent,
    Color? accentBright,
    Color? accentStrong,
    Color? onAccentStrong,
    Color? accentBg,
    Color? quiet,
    Color? sunken,
    Color? success,
    Color? warning,
    Color? danger,
    Color? dangerBg,
    Color? attention,
    Color? attentionBg,
  }) => SbColors(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceRaised: surfaceRaised ?? this.surfaceRaised,
    surfaceHover: surfaceHover ?? this.surfaceHover,
    band: band ?? this.band,
    separator: separator ?? this.separator,
    separatorStrong: separatorStrong ?? this.separatorStrong,
    text: text ?? this.text,
    textMuted: textMuted ?? this.textMuted,
    textDim: textDim ?? this.textDim,
    accent: accent ?? this.accent,
    accentBright: accentBright ?? this.accentBright,
    accentStrong: accentStrong ?? this.accentStrong,
    onAccentStrong: onAccentStrong ?? this.onAccentStrong,
    accentBg: accentBg ?? this.accentBg,
    quiet: quiet ?? this.quiet,
    sunken: sunken ?? this.sunken,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    danger: danger ?? this.danger,
    dangerBg: dangerBg ?? this.dangerBg,
    attention: attention ?? this.attention,
    attentionBg: attentionBg ?? this.attentionBg,
  );

  @override
  SbColors lerp(SbColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SbColors(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      surfaceHover: l(surfaceHover, other.surfaceHover),
      band: l(band, other.band),
      separator: l(separator, other.separator),
      separatorStrong: l(separatorStrong, other.separatorStrong),
      text: l(text, other.text),
      textMuted: l(textMuted, other.textMuted),
      textDim: l(textDim, other.textDim),
      accent: l(accent, other.accent),
      accentBright: l(accentBright, other.accentBright),
      accentStrong: l(accentStrong, other.accentStrong),
      onAccentStrong: l(onAccentStrong, other.onAccentStrong),
      accentBg: l(accentBg, other.accentBg),
      quiet: l(quiet, other.quiet),
      sunken: l(sunken, other.sunken),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      danger: l(danger, other.danger),
      dangerBg: l(dangerBg, other.dangerBg),
      attention: l(attention, other.attention),
      attentionBg: l(attentionBg, other.attentionBg),
    );
  }
}
