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
    this.leading,
    this.detail,
    this.onTap,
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

  /// An icon before the label (in place of [dot]).
  final Widget? leading;

  /// A line under the strip (an agent's live pulse), animated in and out.
  final Widget? detail;

  /// A tap on the strip (it explains a state).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget labelText({bool ellipsis = false}) => Text(
      label,
      maxLines: ellipsis ? 1 : null,
      overflow: ellipsis ? TextOverflow.ellipsis : null,
      style: SbTheme.sans(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: tone),
    );
    final strip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: highlighted ? tone.withValues(alpha: 0.12) : null,
        border: Border(bottom: BorderSide(color: c.separator)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 6),
              ] else if (dot != null) ...[
                SbStateDot(dot!),
                const SizedBox(width: 7),
              ],
              // Alone on its line (no bar, nothing on its right) the label takes the row, and a long one is cut.
              if (progress == null && trailing == null) Expanded(child: labelText(ellipsis: true)) else labelText(),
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
              ] else if (trailing != null)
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
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topLeft,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: detail == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      // The caller keys its line (by its words): a new line fades in over the old one.
                      key: detail!.key ?? const ValueKey('detail'),
                      padding: const EdgeInsets.only(top: 4),
                      child: Align(alignment: Alignment.centerLeft, child: detail),
                    ),
            ),
          ),
        ],
      ),
    );
    return onTap == null ? strip : InkWell(onTap: onTap, child: strip);
  }
}
