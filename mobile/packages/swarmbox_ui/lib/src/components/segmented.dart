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
    // The track's top and bottom 4 px belong to each option's target, so a segment is a 48 px target with its raised
    // chip 40 px tall, as drawn.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(color: c.quiet, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (final (value, label) in options)
            Expanded(
              child: Builder(
                builder: (context) {
                  final chosen = value == selected;
                  final VoidCallback? choose = chosen
                      ? null
                      : () {
                          onHaptic?.call(SbHaptic.selection);
                          onChanged(value);
                        };
                  // The tap on the node itself: a node that excludes its child's semantics loses the child's tap.
                  return Semantics(
                    button: true,
                    inMutuallyExclusiveGroup: true,
                    selected: chosen,
                    label: label,
                    excludeSemantics: true,
                    onTap: choose,
                    child: GestureDetector(
                      key: Key('segment-$label'),
                      behavior: HitTestBehavior.opaque,
                      onTap: choose,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 150),
                          constraints: const BoxConstraints(minHeight: 40),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: chosen ? c.background : const Color(0x00000000),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            label, // sans 14 · 600 chosen, 500 not
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.sans(
                              fontSize: 14,
                              height: 20 / 14,
                              fontWeight: chosen ? FontWeight.w600 : FontWeight.w500,
                              color: chosen ? c.text : c.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
