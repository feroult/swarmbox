import 'package:material_ui/material_ui.dart';

import 'sprites.g.dart';

/// One rectangle of a 16 × 16 sprite, in sprite pixels, with its ARGB colour.
final class SbPixel {
  const SbPixel(this.x, this.y, this.width, this.height, this.argb);

  final int x;
  final int y;
  final int width;
  final int height;
  final int argb;
}

/// An agent's pixel sprite (the Studio's own, from the box), drawn crisp at a multiple of the 16 grid: 16, 32 or 48.
/// An id the app has no sprite for draws the generic agent.
class SbSprite extends StatelessWidget {
  const SbSprite(this.id, {super.key, this.size = 32}) : assert(size % 16 == 0, 'a sprite is drawn on the 16 grid');

  /// claude, codex, opencode, agy, shell, sysop, or agent.
  final String id;
  final double size;

  /// Whether the app has a sprite of its own for [id].
  static bool has(String id) => sbSprites.containsKey(id);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _SpritePainter(sbSprites[id] ?? sbSprites['agent']!)),
    ),
  );
}

class _SpritePainter extends CustomPainter {
  _SpritePainter(this.pixels);

  final List<SbPixel> pixels;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 16;
    final paint = Paint()..isAntiAlias = false;
    for (final p in pixels) {
      paint.color = Color(p.argb);
      canvas.drawRect(Rect.fromLTWH(p.x * unit, p.y * unit, p.width * unit, p.height * unit), paint);
    }
  }

  @override
  bool shouldRepaint(_SpritePainter old) => old.pixels != pixels;
}
