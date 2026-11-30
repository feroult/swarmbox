import 'package:material_ui/material_ui.dart';

import '../sprites/sprite.dart';
import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'dock.dart';

/// Screen 02, while Speak is held (design.css `.voice`), as a panel above the dock: what it does (LISTENING, or that
/// letting go now discards), the agent your words are for, the wave of your voice, the time, and how to end.
///
/// The wave is the microphone's level, newest on the right; under reduced motion it is not drawn (the words stay).
class SbVoicePanel extends StatelessWidget {
  const SbVoicePanel({
    super.key,
    required this.label,
    required this.time,
    required this.hint,
    this.target,
    this.levels = const [],
    this.discarding = false,
  });

  /// `LISTENING`, or `RELEASE TO DISCARD` when the finger slid left.
  final String label;

  /// `0:04`.
  final String time;

  /// `release to send · ← discard`.
  final String hint;
  final SbTarget? target;

  /// The last levels, 0 to 1, oldest first (13 bars, as the design's).
  final List<double> levels;
  final bool discarding;

  static const bars = 13;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final shown = levels.length > bars ? levels.sublist(levels.length - bars) : levels;
    return Semantics(
      liveRegion: true,
      label: '$label, $time',
      child: Container(
        key: const Key('voice-panel'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.separator)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label, // .lbl: mono 11 · +0.12em
              style: SbTheme.mono(
                fontSize: 11,
                height: 16 / 11,
                color: discarding ? c.danger : c.textDim,
              ).copyWith(letterSpacing: 1.3),
            ),
            if (target != null) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SbSprite(target!.sprite, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      target!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.mono(fontSize: 12, fontWeight: FontWeight.w700, color: c.accentBright),
                    ),
                  ),
                ],
              ),
            ],
            if (!still) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 40, // .wave
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < bars; i++) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Container(
                        width: 3,
                        height: 4 + 36 * _at(shown, i),
                        decoration: BoxDecoration(
                          color: discarding ? c.textDim : c.accent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              time, // .time: mono 12, tabular
              style: SbTheme.mono(
                fontSize: 12,
                color: c.textMuted,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            const SizedBox(height: 8),
            Text(
              hint, // .hint2: mono 11
              textAlign: TextAlign.center,
              style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
            ),
          ],
        ),
      ),
    );
  }

  /// The level of bar [i], the newest bars on the right; 0 where there is none yet.
  static double _at(List<double> levels, int i) {
    final from = bars - levels.length;
    return i < from ? 0 : levels[i - from].clamp(0, 1);
  }
}
