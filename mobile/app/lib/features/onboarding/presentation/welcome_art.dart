import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// The welcome pager's illustrations, in the app's pixel style: the agents' own 16-grid sprites in their wells, and
/// what joins them drawn as square pixels. Decoration only: the page's title and text say it all.

/// Page 1, the sysop is home: the sysop in the middle, its agents around it, joined by pixel dots.
class WelcomeHomeArt extends StatelessWidget {
  const WelcomeHomeArt({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    const side = 240.0;
    const around = [
      ('claude', Offset(0.14, 0.18)),
      ('codex', Offset(0.86, 0.22)),
      ('shell', Offset(0.2, 0.86)),
      ('opencode', Offset(0.84, 0.82)),
    ];
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: side,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _PixelLinks(
                  from: const Offset(0.5, 0.5),
                  to: [for (final (_, at) in around) at],
                  color: c.accent.withValues(alpha: 0.55),
                ),
              ),
            ),
            for (final (sprite, at) in around)
              Positioned(
                left: at.dx * side - 26,
                top: at.dy * side - 26,
                child: _Opaque(radius: 14, child: SbSpriteWell(sprite: sprite, size: 52, spriteSize: 32)),
              ),
            const Center(
              child: _Opaque(radius: 14, child: SbSpriteWell(sprite: 'sysop', size: 96, spriteSize: 64)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Page 2, approvals: an agent's held command, and the Allow button filling under a finger as it is held.
class WelcomeApprovalArt extends StatelessWidget {
  const WelcomeApprovalArt({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: 260,
        height: 240,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 24,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.attention.withValues(alpha: 0.5)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SbSpriteWell(sprite: 'claude', size: 40, spriteSize: 32),
                          const SizedBox(width: 12),
                          Expanded(child: _PixelBar(color: c.textDim, cells: 9)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      DecoratedBox(
                        decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(10)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(
                            children: [
                              Text('\$', style: SbTheme.mono(fontSize: 13, color: c.attention)),
                              const SizedBox(width: 8),
                              Expanded(child: _PixelBar(color: c.textMuted, cells: 12)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 40,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: c.separatorStrong),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: _HoldFill(color: c.success, track: c.success.withValues(alpha: 0.18)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(right: 30, bottom: 0, child: Icon(Icons.touch_app_rounded, size: 56, color: c.text)),
          ],
        ),
      ),
    );
  }
}

/// Page 3, Speak: the sysop listening, a pixel waveform, and the microphone.
class WelcomeSpeakArt extends StatelessWidget {
  const WelcomeSpeakArt({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    const heights = [2, 4, 7, 5, 9, 6, 3, 8, 5, 2, 6, 4, 2];
    return ExcludeSemantics(
      child: SizedBox(
        width: 260,
        height: 240,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SbSpriteWell(sprite: 'sysop', size: 72, spriteSize: 48),
            const SizedBox(height: 16),
            SizedBox(
              height: 72,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (final (i, h) in heights.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var k = 0; k < h; k++)
                            Container(
                              width: 8,
                              height: 6,
                              margin: const EdgeInsets.symmetric(vertical: 1),
                              color: (i.isEven ? c.accent : SbBrand.agentCyan).withValues(alpha: 0.5 + 0.05 * h),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: c.accentStrong, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: SbIcon('mic', size: 28, color: c.onAccentStrong),
            ),
          ],
        ),
      ),
    );
  }
}

/// A well's tint is see-through: the page's colour behind it keeps the pixel links from showing through.
class _Opaque extends StatelessWidget {
  const _Opaque({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: SbColors.of(context).background, borderRadius: BorderRadius.circular(radius)),
    child: child,
  );
}

/// A line of text drawn as pixel cells: what the words would be, without words to read.
class _PixelBar extends StatelessWidget {
  const _PixelBar({required this.color, required this.cells});

  final Color color;
  final int cells;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < cells; i++)
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(right: 3),
          color: color.withValues(alpha: i % 4 == 3 ? 0 : 0.7),
        ),
    ],
  );
}

/// The Allow button, two-thirds filled in square steps, as a hold fills it.
class _HoldFill extends StatelessWidget {
  const _HoldFill({required this.color, required this.track});

  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Container(
      height: 40,
      color: track,
      alignment: Alignment.centerLeft,
      child: LayoutBuilder(
        builder: (context, box) {
          const cell = 8.0;
          final filled = (box.maxWidth * 0.66 / cell).floor();
          return Row(
            children: [
              for (var i = 0; i < filled; i++)
                Container(
                  width: cell,
                  height: 40,
                  color: color.withValues(alpha: 0.45 + 0.55 * i / filled),
                ),
            ],
          );
        },
      ),
    ),
  );
}

/// Dotted lines of square pixels from [from] to each of [to] (fractions of the size).
class _PixelLinks extends CustomPainter {
  _PixelLinks({required this.from, required this.to, required this.color});

  final Offset from;
  final List<Offset> to;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    const cell = 4.0;
    const step = 10.0;
    final a = Offset(from.dx * size.width, from.dy * size.height);
    for (final t in to) {
      final b = Offset(t.dx * size.width, t.dy * size.height);
      final length = (b - a).distance;
      final n = (length / step).floor();
      for (var i = 0; i <= n; i++) {
        final p = Offset.lerp(a, b, i / n)!;
        // Snapped to the pixel grid, as the sprites are.
        final x = (p.dx / cell).round() * cell;
        final y = (p.dy / cell).round() * cell;
        canvas.drawRect(Rect.fromLTWH(x - cell / 2, y - cell / 2, cell, cell), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_PixelLinks old) => old.color != color || old.from != from || old.to != to;
}
