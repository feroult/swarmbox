import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';

/// A placeholder block where content is on its way: a rounded shape in the surface's colour that breathes slowly
/// (1.6 s) between two quiet shades, and holds still under reduced motion. Skeletons stand in for what will come, in
/// its shape, instead of a blank screen; wrap a group of them in one `Semantics` label that says what is loading.
class SbSkeleton extends StatefulWidget {
  const SbSkeleton({super.key, this.width, this.height = 12, this.radius = 6, this.circle = false});

  /// A circle of [size] (an avatar, a sprite well's place).
  const SbSkeleton.circle({super.key, required double size}) : width = size, height = size, radius = 0, circle = true;

  /// Null: as wide as its parent lets it be.
  final double? width;
  final double height;
  final double radius;
  final bool circle;

  /// One breath, there and back.
  static const period = Duration(milliseconds: 1600);

  @override
  State<SbSkeleton> createState() => _SbSkeletonState();
}

class _SbSkeletonState extends State<SbSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(vsync: this, duration: SbSkeleton.period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _breath
        ..stop()
        ..value = 0;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  /// Whether it breathes now.
  @visibleForTesting
  bool get breathing => _breath.isAnimating;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _breath,
        builder: (context, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(c.surfaceHover, c.separator, Curves.easeInOut.transform(_breath.value)),
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}
