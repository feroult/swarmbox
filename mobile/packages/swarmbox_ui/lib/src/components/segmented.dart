import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'haptic.dart';

/// A choice of a few, side by side (Settings' theme): a quiet track, the chosen one raised on it. Each option is a
/// button of at least 44 pt for a finger, and a selected one for a screen reader. A change is felt as a
/// [SbHaptic.selection] through [onHaptic].
class SbSegmented<T> extends StatelessWidget {
  const SbSegmented({super.key, required this.options, required this.selected, required this.onChanged, this.onHaptic});

  /// The values and their words, in order.
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Touch feedback on a change; none without it.
  final SbHapticCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.quiet, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (final (value, label) in options)
            Expanded(
              child: Semantics(
                button: true,
                inMutuallyExclusiveGroup: true,
                selected: value == selected,
                label: label,
                excludeSemantics: true,
                child: GestureDetector(
                  key: Key('segment-$label'),
                  behavior: HitTestBehavior.opaque,
                  onTap: value == selected
                      ? null
                      : () {
                          onHaptic?.call(SbHaptic.selection);
                          onChanged(value);
                        },
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 150),
                    constraints: const BoxConstraints(minHeight: 40),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: value == selected ? c.background : const Color(0x00000000),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      label, // sans 14 · 600 chosen, 500 not
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.sans(
                        fontSize: 14,
                        height: 20 / 14,
                        fontWeight: value == selected ? FontWeight.w600 : FontWeight.w500,
                        color: value == selected ? c.text : c.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
