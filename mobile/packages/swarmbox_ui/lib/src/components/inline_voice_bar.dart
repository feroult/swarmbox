import 'package:material_ui/material_ui.dart';

import '../sprites/sprite.dart';
import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'dock.dart';
import 'state_dot.dart';

/// Compact inline voice recording bar that replaces or sits cleanly inside the dock so the screen above stays readable
/// while you speak, plus a matching Whisper transcribing pill.
class SbInlineVoiceBar extends StatelessWidget {
  const SbInlineVoiceBar({
    super.key,
    required this.label,
    required this.time,
    required this.hint,
    required this.discardLabel,
    required this.sendLabel,
    this.target,
    this.levels = const [],
    this.discarding = false,
    this.onDiscard,
    this.onSend,
  });

  final String label;
  final String time;
  final String hint;
  final String discardLabel;
  final String sendLabel;
  final SbTarget? target;
  final List<double> levels;
  final bool discarding;
  final VoidCallback? onDiscard;
  final VoidCallback? onSend;

  static const bars = 13;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final shown = levels.length > bars ? levels.sublist(levels.length - bars) : levels;
    final borderColor = discarding ? c.danger.withValues(alpha: 0.45) : c.accent.withValues(alpha: 0.35);

    return Semantics(
      liveRegion: true,
      label: '$label, $time',
      child: Padding(
        key: const Key('voice-panel'),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: discarding ? c.dangerBg : c.surfaceRaised,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: c.danger, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: SbTheme.mono(
                      fontSize: 10.5,
                      height: 16 / 10.5,
                      fontWeight: FontWeight.w700,
                      color: discarding ? c.danger : c.accent,
                    ),
                  ),
                  if (target != null && !discarding) ...[
                    const SizedBox(width: 8),
                    SbSprite(target!.sprite, size: 16),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        target!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SbTheme.sans(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: c.text),
                      ),
                    ),
                  ] else
                    const Spacer(),
                  if (!still) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 20,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < bars; i++) ...[
                            if (i > 0) const SizedBox(width: 2.5),
                            Container(
                              width: 2.5,
                              height: discarding ? 4 : 4 + 16 * _at(shown, i),
                              decoration: BoxDecoration(
                                color: discarding ? c.danger : c.accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Text(
                    time,
                    style: SbTheme.mono(
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 4, 5, 4),
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.sans(
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: discarding ? FontWeight.w600 : FontWeight.w400,
                        color: discarding ? c.danger : c.textMuted,
                      ),
                    ),
                  ),
                  if (onDiscard != null)
                    TextButton(
                      key: const Key('voice-discard'),
                      onPressed: onDiscard,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        backgroundColor: c.surfaceHover,
                        foregroundColor: c.textMuted,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(discardLabel, style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  if (onSend != null) ...[
                    const SizedBox(width: 6),
                    TextButton(
                      key: const Key('voice-send'),
                      onPressed: onSend,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        backgroundColor: c.accentStrong,
                        foregroundColor: c.onAccentStrong,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(sendLabel, style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static double _at(List<double> levels, int i) {
    final from = bars - levels.length;
    return i < from ? 0 : levels[i - from].clamp(0, 1);
  }
}

/// Compact pill shown while the box's Whisper service transcribes a recorded WAV.
class SbTranscribingBar extends StatelessWidget {
  const SbTranscribingBar({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Container(
        key: const Key('transcribing-bar'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: c.accentBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.accent.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const SbStateDot(SbDot.working),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.sans(fontSize: 12.5, height: 16 / 12.5, fontWeight: FontWeight.w600, color: c.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
