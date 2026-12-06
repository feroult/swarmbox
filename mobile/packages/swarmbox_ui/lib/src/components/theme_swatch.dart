import 'package:material_ui/material_ui.dart';

import '../theme/sb_family.dart';

/// A small live picture of [family] in [brightness], for a list of themes: its screen, a card with a line of text and
/// a dimmer one, its accent and its primary button. Decorative: the row around it says the family's name.
class SbThemeSwatch extends StatelessWidget {
  const SbThemeSwatch({super.key, required this.family, required this.brightness});

  final SbFamily family;
  final Brightness brightness;

  static const Size size = Size(52, 38);

  @override
  Widget build(BuildContext context) {
    final p = family.palette(brightness);
    Widget line(double width, Color color) => Container(
      width: width,
      height: 3,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
    );
    return ExcludeSemantics(
      child: Container(
        key: ValueKey('swatch-${family.id}-${brightness.name}'),
        width: size.width,
        height: size.height,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: p.bg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: p.borderStrong),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                ),
                const Spacer(),
                Container(
                  width: 14,
                  height: 7,
                  decoration: BoxDecoration(color: p.btn, borderRadius: BorderRadius.circular(4)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(4)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [line(24, p.text), const SizedBox(height: 3), line(16, p.textDim)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
