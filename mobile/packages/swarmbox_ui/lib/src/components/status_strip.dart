import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'state_dot.dart';

/// A compact, single-line status strip directly under a screen header: state label, optional thin progress bar, and
/// trailing metadata (progress percentage, changed files, or current folder).
class SbStatusStrip extends StatelessWidget {
  const SbStatusStrip({
    super.key,
    required this.label,
    required this.tone,
    this.dot,
    this.progress,
    this.progressColor,
    this.trailing,
    this.highlighted = false,
  });

  final String label;
  final Color tone;
  final SbDot? dot;

  /// 0..100 when a progress bar should fill the middle space.
  final int? progress;
  final Color? progressColor;
  final String? trailing;

  /// Subtle tinted background for attention/waiting states.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: highlighted ? tone.withValues(alpha: 0.12) : null,
        border: Border(bottom: BorderSide(color: c.separator)),
      ),
      child: Row(
        children: [
          if (dot != null) ...[SbStateDot(dot!), const SizedBox(width: 7)],
          Text(
            label,
            style: SbTheme.sans(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: tone),
          ),
          if (progress != null) ...[
            const SizedBox(width: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: SizedBox(
                  height: 4,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: c.surfaceHover),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: (progress!.clamp(0, 100)) / 100,
                        child: ColoredBox(color: progressColor ?? tone),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else
            const Spacer(),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            Flexible(
              flex: progress != null ? 0 : 1,
              child: Text(
                trailing!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
