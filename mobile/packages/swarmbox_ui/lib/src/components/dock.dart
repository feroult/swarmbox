import 'package:material_ui/material_ui.dart';

import '../icons/icon.dart';
import '../sprites/sprite.dart';
import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';

/// The agent a goal will name: the chip in the capsule (design.css `.target`).
final class SbTarget {
  const SbTarget({required this.sprite, required this.name});

  final String sprite;
  final String name;
}

/// The dock at the foot of the sysop's screens (design.css `.dock`): the capsule where you tell the sysop (with the
/// pointed agent as its target), Stop while a goal runs, and Speak, the strongest control (ux §1).
class SbDock extends StatelessWidget {
  const SbDock({
    super.key,
    required this.placeholder,
    required this.speakLabel,
    this.target,
    this.onCapsule,
    this.onClearTarget,
    this.stopLabel,
    this.onStop,
    this.onSpeak,
    this.speakWithLabel = false,
  });

  /// What the empty capsule says: `Steer…`, `Tell the sysop…`.
  final String placeholder;
  final SbTarget? target;
  final VoidCallback? onCapsule;
  final VoidCallback? onClearTarget;

  /// Stop shows while a goal runs: give its label to show it.
  final String? stopLabel;
  final VoidCallback? onStop;

  final String speakLabel;
  final VoidCallback? onSpeak;

  /// Speak with its word, not only the microphone (the screens without Stop).
  final bool speakWithLabel;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: placeholder,
              child: GestureDetector(
                key: const Key('dock-capsule'),
                behavior: HitTestBehavior.opaque,
                onTap: onCapsule,
                child: Container(
                  height: 48,
                  padding: EdgeInsets.fromLTRB(target == null ? 16 : 8, 0, 16, 0),
                  decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
                  child: LayoutBuilder(
                    builder: (context, box) => Row(
                      children: [
                        if (target != null) ...[
                          // The chip keeps its size, up to 70 % of the capsule: with large text its name is ellipsed
                          // and the placeholder keeps the rest.
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.7),
                            child: _TargetChip(target: target!, onClear: onClearTarget),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            placeholder, // sans 15, dim
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.sans(fontSize: 15, color: c.textDim),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (stopLabel != null) ...[
            const SizedBox(width: 8),
            _SquareButton(
              key: const Key('dock-stop'),
              label: stopLabel!,
              background: c.dangerBg,
              onPressed: onStop,
              child: SbIcon('stop', color: c.danger),
            ),
          ],
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: speakLabel,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('dock-speak'),
              onTap: onSpeak,
              child: Container(
                height: 48,
                padding: EdgeInsets.fromLTRB(speakWithLabel ? 16 : 15, 0, speakWithLabel ? 18 : 15, 0),
                decoration: BoxDecoration(color: c.accentStrong, borderRadius: BorderRadius.circular(14)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SbIcon('mic', color: c.onAccentStrong),
                    if (speakWithLabel) ...[
                      const SizedBox(width: 8),
                      Text(
                        speakLabel, // sans 15 · 600
                        style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600, color: c.onAccentStrong),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The pointed agent in the capsule (design.css `.target`): its sprite and name; a tap clears it.
class _TargetChip extends StatelessWidget {
  const _TargetChip({required this.target, this.onClear});

  final SbTarget target;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return GestureDetector(
      key: const Key('dock-target'),
      onTap: onClear,
      child: Container(
        height: 32,
        padding: const EdgeInsets.fromLTRB(8, 0, 10, 0),
        decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(9)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SbSprite(target.sprite, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                target.name, // mono 12 · 700, the bright accent
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.mono(fontSize: 12, fontWeight: FontWeight.w700, color: c.accentBright),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stop: 48 × 48, radius 14 (design.css `.stop`).
class _SquareButton extends StatelessWidget {
  const _SquareButton({super.key, required this.label, required this.background, required this.child, this.onPressed});

  final String label;
  final Color background;
  final Widget child;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
        child: child,
      ),
    ),
  );
}
