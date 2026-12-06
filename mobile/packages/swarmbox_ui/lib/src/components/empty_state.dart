import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'sprite_well.dart';

/// A place with nothing in it yet, said kindly: a small illustration (the agents' sprites, gathered on a soft halo),
/// a title, a line of why or what next, and the actions that fill it, the first one primary. The actions are the
/// caller's buttons (48 pt tall, thumb-sized), stacked full width so they are easy to reach.
class SbEmptyState extends StatelessWidget {
  const SbEmptyState({
    super.key,
    required this.title,
    this.body,
    this.sprites = const ['codex', 'claude', 'opencode'],
    this.actions = const [],
  });

  final String title;
  final String? body;

  /// The illustration's sprites, left, centre (larger, in front) and right; empty for no illustration.
  final List<String> sprites;

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sprites.isNotEmpty) ...[
            ExcludeSemantics(child: _Gathering(sprites: sprites)),
            const SizedBox(height: 20),
          ],
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w700, color: c.text),
            ),
          ),
          if (body case final body?) ...[
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 13.5, height: 20 / 13.5, color: c.textMuted),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 20),
            for (final (i, action) in actions.indexed) ...[if (i > 0) const SizedBox(height: 8), action],
          ],
        ],
      ),
    );
  }
}

/// The sprites side by side on a halo, the centre one larger and in front, the others dimmed behind it.
class _Gathering extends StatelessWidget {
  const _Gathering({required this.sprites});

  final List<String> sprites;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final centre = sprites.length > 1 ? sprites[1] : sprites.first;
    final sides = [if (sprites.length > 1) sprites.first, if (sprites.length > 2) sprites[2]];
    return SizedBox(
      height: 120,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [c.accentBg, c.accentBg.withValues(alpha: 0)]),
            ),
          ),
          if (sides.isNotEmpty)
            Transform.translate(
              offset: const Offset(-52, 10),
              child: Transform.rotate(angle: -0.14, child: SbSpriteWell(sprite: sides.first, size: 44, dimmed: true)),
            ),
          if (sides.length > 1)
            Transform.translate(
              offset: const Offset(52, 10),
              child: Transform.rotate(angle: 0.14, child: SbSpriteWell(sprite: sides[1], size: 44, dimmed: true)),
            ),
          SbSpriteWell(sprite: centre, size: 60, spriteSize: 32, ringColor: c.background),
        ],
      ),
    );
  }
}
