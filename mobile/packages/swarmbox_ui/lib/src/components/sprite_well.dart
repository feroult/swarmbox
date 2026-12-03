import 'package:material_ui/material_ui.dart';

import '../brand/brand.dart';
import '../sprites/sprite.dart';
import '../theme/sb_colors.dart';
import 'state_dot.dart';

/// A tinted rounded container for an agent's pixel sprite, with an optional live state dot in the bottom-right corner.
///
/// The tint comes from the agent's own brand colour (Claude coral, Codex green, Agy violet, OpenCode amber, Sysop
/// violet/cyan, Shell lavender) at low alpha, keeping the surface calm in both Mocha and Latte.
class SbSpriteWell extends StatelessWidget {
  const SbSpriteWell({
    super.key,
    required this.sprite,
    this.size = 44,
    this.spriteSize,
    this.dot,
    this.ringColor,
    this.dimmed = false,
  });

  final String sprite;

  /// The squircle's side length (44 for list cards, 32 for compact headers, 52 for hero cards).
  final double size;

  /// The pixel sprite inside (must be a multiple of 16: 16, 32, or 48).
  final double? spriteSize;

  /// Optional live state dot anchored to the bottom-right corner.
  final SbDot? dot;

  /// Background colour for the dot's cutout ring; defaults to [SbColors.surfaceRaised].
  final Color? ringColor;

  /// Parked or inactive sessions render the sprite slightly faded.
  final bool dimmed;

  /// Brand accent colour for [sprite], used for tinted wells and thin progress bars.
  static Color accentOf(String sprite) => switch (sprite) {
    'claude' => const Color(0xFFD97757),
    'codex' => const Color(0xFF4ADE80),
    'agy' => const Color(0xFF8B5CF6),
    'opencode' => const Color(0xFFFACC15),
    'sysop' => SbBrand.violet,
    'shell' => const Color(0xFFA78BFA),
    _ => SbBrand.lilac,
  };

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final accent = accentOf(sprite);
    final borderAccent = sprite == 'sysop' ? SbBrand.agentCyan : accent;
    final radius = (size * 0.28).clamp(8.0, 14.0);
    final iconSize = spriteSize ?? (size >= 40 ? 32.0 : 16.0);

    final box = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: sprite == 'sysop' ? 0.16 : 0.12),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderAccent.withValues(alpha: 0.26)),
      ),
      child: Opacity(
        opacity: dimmed ? 0.6 : 1,
        child: SbSprite(sprite, size: iconSize),
      ),
    );

    if (dot == null) return box;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          box,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(color: ringColor ?? c.surfaceRaised, shape: BoxShape.circle),
              child: SbStateDot(dot!),
            ),
          ),
        ],
      ),
    );
  }
}
