import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../settings/domain/box_settings_info.dart';
import '../application/speak_controller.dart';
import '../application/speech_settings.dart';
import '../domain/speech.dart';
import '../domain/wav.dart';

/// How far the bar (or the finger holding the mic) slides to the left before letting go discards.
const voiceDiscardDistance = 80.0;

/// The last seconds of a recording, when the timer turns amber: it sends by itself at the limit.
const _lastSeconds = Duration(seconds: 10);

/// Speak, alive (M78): while recording, the dock's place shows who hears it, the language they hear it in, the time,
/// and the microphone's level as live bars (a still meter under reduced motion); then Discard and Send.
///
/// Slide to cancel: held, the finger on the mic slides left ([SpeechRecording.discarding] comes from the controller);
/// tapped, the bar itself is swiped left. Either way it turns red past [voiceDiscardDistance] and letting go discards.
class VoiceRecordingBar extends ConsumerStatefulWidget {
  const VoiceRecordingBar({super.key, required this.recording, this.target});

  final SpeechRecording recording;

  /// Who hears it: the pointed agent through the sysop, or the agent spoken to directly.
  final SbTarget? target;

  @override
  ConsumerState<VoiceRecordingBar> createState() => _VoiceRecordingBarState();
}

class _VoiceRecordingBarState extends ConsumerState<VoiceRecordingBar> {
  double _drag = 0;

  SpeakController get _speak => ref.read(speakProvider.notifier);

  void _onDrag(DragUpdateDetails d) {
    final next = (_drag + d.delta.dx).clamp(-voiceDiscardDistance * 1.6, 0.0);
    final was = _drag <= -voiceDiscardDistance;
    final now = next <= -voiceDiscardDistance;
    setState(() => _drag = next);
    if (was != now) _speak.slide(discarding: now);
  }

  void _onDragEnd(DragEndDetails _) {
    final discard = _drag <= -voiceDiscardDistance;
    setState(() => _drag = 0);
    if (discard) {
      _speak.release(discard: true);
    } else {
      _speak.slide(discarding: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = SbColors.of(context);
    final r = widget.recording;
    final still = MediaQuery.disableAnimationsOf(context);
    final discarding = r.discarding;
    final tone = discarding ? c.danger : (r.direct ? c.warning : c.accent);
    final language = _languageCode(context, ref.watch(speechLanguageProvider));
    final target = widget.target;
    final label = discarding ? l10n.voiceDiscarding : (r.direct ? l10n.voiceSpeakTo : l10n.voiceListening);
    final time = l10n.voiceTime(r.elapsed.inMinutes, (r.elapsed.inSeconds % 60).toString().padLeft(2, '0'));
    final ending = voiceMaxLength - r.elapsed <= _lastSeconds;
    final hint = discarding
        ? l10n.voiceHintLetGo
        : r.held
        ? l10n.voiceHintHeld
        : l10n.voiceHintTap;

    final card = Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      decoration: BoxDecoration(
        color: discarding ? c.dangerBg : c.surfaceRaised,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tone.withValues(alpha: 0.4)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: c.danger, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Semantics(
                liveRegion: true,
                label: target == null || discarding ? label : '$label ${target.name}',
                excludeSemantics: true,
                child: Text(
                  label,
                  style: SbTheme.mono(fontSize: 10.5, height: 16 / 10.5, fontWeight: FontWeight.w700, color: tone),
                ),
              ),
              if (target != null && !discarding) ...[
                const SizedBox(width: 8),
                SbSprite(target.sprite, size: 16),
                const SizedBox(width: 5),
                Expanded(
                  child: ExcludeSemantics(
                    child: Text(
                      target.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.sans(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: c.text),
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (language != null) ...[
                const SizedBox(width: 8),
                Semantics(
                  label: l10n.voiceLanguage(language.$2),
                  excludeSemantics: true,
                  child: Container(
                    key: const Key('voice-language'),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: c.surfaceHover, borderRadius: BorderRadius.circular(5)),
                    child: Text(
                      language.$1,
                      style: SbTheme.mono(
                        fontSize: 10,
                        height: 14 / 10,
                        fontWeight: FontWeight.w600,
                        color: c.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Text(
                time,
                key: const Key('voice-time'),
                style: SbTheme.mono(
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w600,
                  color: ending ? c.warning : c.textMuted,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: still
                ? _StillMeter(level: _peak(r.levels), color: tone, off: c.separatorStrong)
                : _LevelBars(levels: r.levels, color: tone, quiet: discarding),
          ),
        ],
      ),
    );

    final controls = Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 5, 4),
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tone.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          if (!discarding) ...[SbIcon('back', size: 14, color: c.textDim), const SizedBox(width: 6)],
          Expanded(
            child: Text(
              hint,
              key: const Key('voice-hint'),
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
          // Held, the finger on the mic says it all (let go sends, slide discards): no buttons under it.
          if (!r.held) ...[
            TextButton(
              key: const Key('voice-discard'),
              onPressed: () => _speak.release(discard: true),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                backgroundColor: c.surfaceHover,
                foregroundColor: c.textMuted,
                shape: const StadiumBorder(),
              ),
              child: Text(l10n.voiceDiscard, style: SbTheme.sans(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 6),
            TextButton(
              key: const Key('voice-send'),
              onPressed: _speak.release,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                backgroundColor: r.direct ? c.warning : c.accentStrong,
                foregroundColor: r.direct ? c.background : c.onAccentStrong,
                shape: const StadiumBorder(),
              ),
              child: Text(l10n.voiceSend, style: SbTheme.sans(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
          ],
        ],
      ),
    );

    return GestureDetector(
      key: const Key('voice-panel'),
      behavior: HitTestBehavior.opaque,
      // Tapped, the bar is swiped away to discard; held, the slide is the finger's on the mic.
      onHorizontalDragUpdate: r.held ? null : _onDrag,
      onHorizontalDragEnd: r.held ? null : _onDragEnd,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Transform.translate(
          // The bar follows the finger with resistance, so its words stay readable while it says what letting go does.
          offset: Offset(_drag * 0.3, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [card, const SizedBox(height: 8), controls],
          ),
        ),
      ),
    );
  }

  /// The loudest of the last half second: the still meter holds it, so it reads without moving at every chunk.
  static double _peak(List<double> levels) => levels.reversed.take(5).fold(0.0, (top, l) => l > top ? l : top);

  /// The box's agents' language as a short code and its name; `auto` follows the app's language (M32).
  static (String, String)? _languageCode(BuildContext context, BoxLanguage? language) {
    final l10n = context.l10n;
    final portuguese = switch (language) {
      null => null,
      BoxLanguage.english => false,
      BoxLanguage.portuguese => true,
      BoxLanguage.auto => Localizations.localeOf(context).languageCode == 'pt',
    };
    if (portuguese == null) return null;
    return portuguese ? ('PT-BR', l10n.languagePortuguese) : ('EN', l10n.languageEnglish);
  }
}

/// The microphone's last levels as bars across the bar, the newest on the right; each eases to its height.
class _LevelBars extends StatelessWidget {
  const _LevelBars({required this.levels, required this.color, required this.quiet});

  final List<double> levels;
  final Color color;
  final bool quiet;

  static const _height = 28.0;

  @override
  Widget build(BuildContext context) {
    final from = speechLevels - levels.length;
    return SizedBox(
      key: const Key('voice-level-bars'),
      height: _height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < speechLevels; i++)
            AnimatedContainer(
              duration: speechTick,
              curve: Curves.easeOut,
              width: 4,
              height: quiet ? 4 : 4 + (_height - 4) * (i < from ? 0 : levels[i - from].clamp(0.0, 1.0)),
              decoration: BoxDecoration(
                color: i < from ? color.withValues(alpha: 0.35) : color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

/// Under reduced motion: a still meter, its segments lit up to the current level, without movement in between.
class _StillMeter extends StatelessWidget {
  const _StillMeter({required this.level, required this.color, required this.off});

  final double level;
  final Color color;
  final Color off;

  static const _segments = 10;

  @override
  Widget build(BuildContext context) {
    final lit = (level.clamp(0.0, 1.0) * _segments).round();
    return SizedBox(
      key: const Key('voice-level-meter'),
      height: 8,
      child: Row(
        children: [
          for (var i = 0; i < _segments; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: Container(
                height: 8,
                decoration: BoxDecoration(color: i < lit ? color : off, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
