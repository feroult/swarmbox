import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/breakpoints.dart';
import '../../agents/domain/agent_card.dart';
import '../../voice/application/speak_controller.dart';
import '../../voice/domain/speech.dart';
import '../application/sysop_home_provider.dart';
import '../domain/sysop_home.dart';
import 'command_words.dart';

/// The dock at the foot of Home, Agent, and Sysop screens.
///
/// Uses [SbInlineVoiceBar] while recording and [SbTranscribingBar] while the box's Whisper transcribes the WAV, so the
/// screen above stays visible while you speak.
class SysopDock extends ConsumerStatefulWidget {
  const SysopDock({
    super.key,
    required this.placeholder,
    this.targetPlaceholder,
    this.target,
    this.onClearTarget,
    this.agentHint,
    this.showStop = false,
    this.speakWithLabel = false,
    this.onSendOverride,
    this.leading,
    this.topBanner,
    this.directStyle = false,
    this.focusNode,
  });

  final String placeholder;
  final String? targetPlaceholder;
  final AgentCard? target;
  final VoidCallback? onClearTarget;
  final String? agentHint;
  final bool showStop;
  final bool speakWithLabel;

  /// Optional override when the dock sends straight into an agent's terminal (`DIRECT` mode).
  final Future<void> Function(String text)? onSendOverride;

  /// Optional leading widget inside the dock row (such as the `SYSOP | DIRECT` segmented switch).
  final Widget? leading;

  /// Optional status line above the dock row (such as the amber warning in `DIRECT` mode).
  final Widget? topBanner;

  /// Highlights the capsule in warning/amber when typing directly into a terminal.
  final bool directStyle;

  /// The field's focus, when the screen moves it there (the Lens's "Say another way…"); the dock's own without it.
  final FocusNode? focusNode;

  @override
  ConsumerState<SysopDock> createState() => _SysopDockState();
}

class _SysopDockState extends ConsumerState<SysopDock> {
  final _text = TextEditingController();
  final _own = FocusNode();
  FocusNode get _focus => widget.focusNode ?? _own;
  int _pending = 0;
  String? _failure;
  String? _why;

  @override
  void dispose() {
    _text.dispose();
    _own.dispose();
    super.dispose();
  }

  String? get _hint => widget.agentHint ?? ref.read(sysopHomeProvider)?.pointed?.agentId;

  /// The messages typed and not yet taken by the box, sent one after the other.
  Future<void> _queue = Future.value();

  /// What was typed leaves the field at once, which keeps its focus (and the phone's keyboard) for the next message; that
  /// one waits its turn, never dropped, while the box confirms this one. A message not sent comes back to the field.
  Future<void> _submit(String text) {
    if (text.trim().isEmpty) return Future.value();
    _text.clear();
    setState(() {
      _pending++;
      _failure = _why = null;
    });
    return _queue = _queue.then((_) async {
      try {
        if (widget.onSendOverride != null) {
          await widget.onSendOverride!(text);
        } else {
          await ref.read(sysopCommandsProvider).sendGoal(text, agentHint: _hint);
        }
      } on CommandFailure catch (f) {
        if (mounted) {
          _failure = context.failureWords(f.kind);
          if (_text.text.isEmpty) {
            _text.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }
        }
      } finally {
        if (mounted) setState(() => _pending--);
      }
    });
  }

  Future<void> _stop() async {
    setState(() => _failure = null);
    try {
      await ref.read(sysopCommandsProvider).stop();
    } on CommandFailure catch (f) {
      if (mounted) setState(() => _failure = context.failureWords(f.kind));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = SbColors.of(context);
    final unable = ref.watch(unableProvider);
    final speakUnable = ref.watch(speakUnableProvider);
    final speech = ref.watch(speakProvider);
    final speak = ref.read(speakProvider.notifier);

    ref.listen<Speech>(speakProvider, (_, next) {
      if (next case SpeechReview(:final text)) {
        _text.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        speak.acknowledgeReview();
      }
    });

    final target = widget.target == null ? null : SbTarget(sprite: widget.target!.sprite, name: widget.target!.title);

    final isRecording = speech is SpeechRecording;
    final isTranscribing = speech is SpeechSending;
    final canRetryVoice = speech is SpeechDone && speech.canRetry;

    final (String?, Color?) voiceLine = switch (speech) {
      SpeechDone(:final outcome) => (
        outcome == SpeechOutcome.denied
            ? '${l10n.voiceOutcome(outcome.name)}. ${l10n.voiceDeniedHow}'
            : l10n.voiceOutcome(outcome.name),
        outcome == SpeechOutcome.sent || outcome == SpeechOutcome.discarded || outcome == SpeechOutcome.tooShort
            ? c.textDim
            : c.danger,
      ),
      _ => (null, null),
    };

    final (text, color) = voiceLine.$1 != null
        ? voiceLine
        : _pending > 0
        ? (l10n.sending, c.textDim)
        : _failure != null
        ? (_failure, c.danger)
        : _why != null
        ? (_why, c.textDim)
        // Offline, the disabled field's placeholder says it, and the screen's banner says since when (M59).
        : unable != null && unable != Unable.offline
        ? (context.unableWords(unable), c.textDim)
        : (null, null);
    final offline = unable == Unable.offline;
    final placeholder = offline ? l10n.staleDockOffline : widget.placeholder;

    // A phone on its side: one short row, so the content keeps most of the height (mobile plan §2 flaw 4).
    final compact = context.isPhoneLandscape;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.background,
        border: Border(top: BorderSide(color: c.separator)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (speech case SpeechRecording(:final elapsed, :final levels, :final discarding))
            SbInlineVoiceBar(
              label: discarding ? l10n.voiceDiscarding : l10n.voiceListening,
              time: l10n.voiceTime(elapsed.inMinutes, (elapsed.inSeconds % 60).toString().padLeft(2, '0')),
              hint: l10n.voiceHint,
              discardLabel: l10n.voiceDiscard,
              sendLabel: l10n.voiceSendArrow,
              target: target,
              levels: levels,
              discarding: discarding,
              onDiscard: () => speak.release(discard: true),
              onSend: speak.release,
            )
          else if (isTranscribing)
            SbTranscribingBar(label: l10n.voiceTranscribing)
          else if (speech case SpeechUndo(:final text))
            Padding(
              key: const Key('voice-undo-bar'),
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.text),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: const Key('voice-undo'),
                    onPressed: speak.undo,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      backgroundColor: c.accentBg,
                      foregroundColor: c.accent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                    ),
                    child: Text(
                      context.l10n.voiceUndo,
                      style: SbTheme.sans(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            if (widget.topBanner != null) widget.topBanner!,
            if (text != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: canRetryVoice
                    ? Row(
                        children: [
                          Expanded(
                            child: Text(
                              text,
                              key: const Key('dock-line'),
                              style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: color),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            key: const Key('voice-retry'),
                            onPressed: speak.retry,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 28),
                              tapTargetSize: MaterialTapTargetSize.padded,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              backgroundColor: c.accentBg,
                              foregroundColor: c.accent,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                            ),
                            child: Text(
                              context.l10n.voiceRetry,
                              style: SbTheme.sans(fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      )
                    : Text(
                        text,
                        key: const Key('dock-line'),
                        style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: color),
                      ),
              ),
          ],
          // The gold prototype's capsule (the field with the mic inside) whenever nothing else needs room: no agent
          // pointed at and no goal to stop.
          // Offline, nothing can be sent or stopped: the plain capsule, its placeholder saying why (M59).
          if (widget.leading != null || offline || (target == null && !widget.showStop))
            Offstage(
              offstage: isRecording || isTranscribing,
              child: Padding(
                padding: compact ? SbDock.compactPadding : SbDock.padding,
                child: Row(
                  children: [
                    // Offline, a mode to send in means nothing: the field takes the row, its placeholder whole.
                    if (widget.leading != null && !offline) ...[widget.leading!, const SizedBox(width: 8)],
                    Expanded(
                      child: _DirectOrSysopCapsule(
                        controller: _text,
                        focusNode: _focus,
                        placeholder: placeholder,
                        directStyle: widget.directStyle,
                        enabled: unable == null,
                        speakEnabled: speakUnable == null,
                        onSubmit: _submit,
                        onSpeakTap: () {
                          if (speakUnable != null) {
                            setState(() => _why = context.unableWords(speakUnable));
                          } else {
                            setState(() => _failure = _why = null);
                            speak.press(agentHint: _hint);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Offstage(
              offstage: isRecording || isTranscribing,
              child: SbDock(
                placeholder: offline || target == null ? placeholder : (widget.targetPlaceholder ?? widget.placeholder),
                target: target,
                onClearTarget: widget.onClearTarget,
                controller: _text,
                focusNode: _focus,
                sendLabel: l10n.dockSend,
                onSubmit: unable != null ? null : _submit,
                stopLabel: widget.showStop ? l10n.stop : null,
                onStop: unable != null ? null : _stop,
                speakLabel: l10n.speak,
                speakWithLabel: widget.speakWithLabel,
                compact: compact,
                speakEnabled: speakUnable == null,
                recording: isRecording,
                onHaptic: ref.read(hapticsProvider).play,
                onSpeak: speakUnable != null
                    ? () => setState(() => _why = context.unableWords(speakUnable))
                    : () {
                        setState(() => _failure = _why = null);
                        if (isRecording) {
                          speak.release();
                        } else {
                          speak.press(agentHint: _hint);
                        }
                      },
              ),
            ),
        ],
      ),
    );
  }
}

class _DirectOrSysopCapsule extends StatefulWidget {
  const _DirectOrSysopCapsule({
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.directStyle,
    required this.enabled,
    required this.speakEnabled,
    required this.onSubmit,
    required this.onSpeakTap,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final bool directStyle;
  final bool enabled;
  final bool speakEnabled;
  final ValueChanged<String> onSubmit;
  final VoidCallback onSpeakTap;

  @override
  State<_DirectOrSysopCapsule> createState() => _DirectOrSysopCapsuleState();
}

class _DirectOrSysopCapsuleState extends State<_DirectOrSysopCapsule> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final has = widget.controller.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final border = widget.directStyle ? c.warning.withValues(alpha: 0.45) : c.separatorStrong;
    final bg = widget.directStyle ? c.warning.withValues(alpha: 0.08) : c.surfaceRaised;
    return Container(
      height: 48,
      padding: const EdgeInsets.fromLTRB(14, 0, 5, 0),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      // The hairline drawn over, not inset: the mic and Send keep the capsule's whole 48 px as their tap target.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('dock-field'),
              controller: widget.controller,
              focusNode: widget.focusNode,
              enabled: widget.enabled,
              textInputAction: TextInputAction.send,
              onSubmitted: widget.enabled ? widget.onSubmit : null,
              onEditingComplete: () {}, // Enter keeps the focus and the keyboard
              style: widget.directStyle
                  ? SbTheme.mono(fontSize: 12.5, color: c.text)
                  : SbTheme.sans(fontSize: 14.5, color: c.text),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: widget.placeholder,
                hintMaxLines: 1,
                hintStyle: (widget.directStyle
                    ? SbTheme.mono(fontSize: 12.5, color: c.textDim)
                    : SbTheme.sans(fontSize: 14.5, color: c.textDim)),
              ),
            ),
          ),
          const SizedBox(width: 4),
          if (_hasText)
            IconButton(
              key: const Key('dock-send'),
              tooltip: context.l10n.dockSend,
              constraints: const BoxConstraints.tightFor(width: 38, height: 38),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                backgroundColor: widget.directStyle ? c.warning : c.accentStrong,
                foregroundColor: widget.directStyle ? c.background : c.onAccentStrong,
                tapTargetSize: MaterialTapTargetSize.padded,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: widget.enabled ? () => widget.onSubmit(widget.controller.text) : null,
              icon: SbIcon('send', size: 16, color: widget.directStyle ? c.background : c.onAccentStrong),
            )
          else
            IconButton(
              key: const Key('dock-speak'),
              tooltip: context.l10n.speak,
              constraints: const BoxConstraints.tightFor(width: 38, height: 38),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                backgroundColor: widget.speakEnabled ? c.accentStrong : c.surfaceHover,
                foregroundColor: widget.speakEnabled ? c.onAccentStrong : c.textDim,
                tapTargetSize: MaterialTapTargetSize.padded,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: widget.onSpeakTap,
              icon: SbIcon('mic', size: 16, color: widget.speakEnabled ? c.onAccentStrong : c.textDim),
            ),
        ],
      ),
    );
  }
}
