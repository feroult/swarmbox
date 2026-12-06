import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/breakpoints.dart';
import '../../agents/domain/agent_card.dart';
import '../../voice/application/speak_controller.dart';
import '../../voice/application/speech_settings.dart';
import '../../voice/domain/speech.dart';
import '../../voice/presentation/voice_recording_bar.dart';
import '../application/sysop_home_provider.dart';
import '../domain/sysop_home.dart';
import 'command_words.dart';

/// The dock at the foot of Home, Agent, and Sysop screens.
///
/// Uses [VoiceRecordingBar] while recording and [SbTranscribingBar] while the box's Whisper transcribes the WAV, so the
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
    this.speakTo,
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

  /// The agent a long press on the mic speaks straight to (the Lens), its words typed into its terminal; in
  /// [directStyle] a tap does too. Without it, a long press holds to talk to the sysop.
  final AgentCard? speakTo;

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

  /// Speak, tapped or held ([held]); straight to [SysopDock.speakTo] when held on the Lens or tapped in Direct mode.
  void _speakPress({bool held = false, bool direct = false}) {
    setState(() => _failure = _why = null);
    final to = widget.speakTo;
    final toAgent = to != null && (held || direct || widget.directStyle);
    ref.read(speakProvider.notifier).press(agentHint: toAgent ? to.agentId : _hint, held: held, direct: toAgent);
  }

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
    final openMicSettings = ref.watch(openMicSettingsProvider);
    // A refused microphone is allowed again in the phone's settings: the line offers to go there.
    final micSettings = speech is SpeechDone && speech.outcome == SpeechOutcome.denied ? openMicSettings : null;

    final (String?, Color?) voiceLine = switch (speech) {
      SpeechDone(:final outcome) => (
        outcome == SpeechOutcome.denied && openMicSettings == null
            ? '${l10n.voiceOutcome(outcome.name)}. ${l10n.voiceDeniedWeb}'
            : l10n.voiceOutcome(outcome.name),
        switch (outcome) {
          SpeechOutcome.sent || SpeechOutcome.sentToAgent || SpeechOutcome.discarded => c.textDim,
          SpeechOutcome.tooShort => c.warning,
          _ => c.danger,
        },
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
          if (speech is SpeechRecording)
            VoiceRecordingBar(
              recording: speech,
              target: speech.direct && widget.speakTo != null
                  ? SbTarget(sprite: widget.speakTo!.sprite, name: widget.speakTo!.title)
                  : target,
            )
          else if (isTranscribing)
            SbTranscribingBar(label: l10n.voiceTranscribing)
          else if (speech case SpeechUndo(:final text, :final direct))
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
                      style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: direct ? c.warning : c.text),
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
                child: canRetryVoice || micSettings != null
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
                            key: Key(canRetryVoice ? 'voice-retry' : 'voice-mic-settings'),
                            onPressed: canRetryVoice ? speak.retry : micSettings,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 28),
                              tapTargetSize: MaterialTapTargetSize.padded,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              backgroundColor: c.accentBg,
                              foregroundColor: c.accent,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                            ),
                            child: Text(
                              canRetryVoice ? context.l10n.voiceRetry : '${context.l10n.voiceMicSettings} ›',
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
                        speakHint: widget.speakTo == null ? null : l10n.voiceSpeakDirectHint(widget.speakTo!.title),
                        onSpeakTap: () {
                          if (speakUnable != null) {
                            setState(() => _why = context.unableWords(speakUnable));
                          } else {
                            _speakPress();
                          }
                        },
                        onSpeakHold: speakUnable != null ? null : () => _speakPress(held: true),
                        onSpeakSlide: (discarding) => speak.slide(discarding: discarding),
                        onSpeakLetGo: speak.release,
                        onSpeakDirect: speakUnable != null ? null : () => _speakPress(direct: true),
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
                          _speakPress();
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
    this.speakHint,
    this.onSpeakHold,
    this.onSpeakSlide,
    this.onSpeakLetGo,
    this.onSpeakDirect,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final bool directStyle;
  final bool enabled;
  final bool speakEnabled;
  final ValueChanged<String> onSubmit;
  final VoidCallback onSpeakTap;

  /// What a long press on the mic does, for a screen reader (the Lens: speak straight to the agent).
  final String? speakHint;

  /// A long press on the mic: hold to talk, slide left to discard ([onSpeakSlide]), let go to send ([onSpeakLetGo]).
  final VoidCallback? onSpeakHold;
  final ValueChanged<bool>? onSpeakSlide;
  final VoidCallback? onSpeakLetGo;

  /// A screen reader's long press: records straight to the agent, ended with Send.
  final VoidCallback? onSpeakDirect;

  @override
  State<_DirectOrSysopCapsule> createState() => _DirectOrSysopCapsuleState();
}

class _DirectOrSysopCapsuleState extends State<_DirectOrSysopCapsule> {
  bool _hasText = false;
  bool _holding = false;
  bool _armed = false;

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
      constraints: const BoxConstraints(minHeight: 48),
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
              textAlignVertical: TextAlignVertical.center,
              style: widget.directStyle
                  ? SbTheme.mono(fontSize: 12.5, color: c.text)
                  : SbTheme.sans(fontSize: 14.5, color: c.text),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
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
            GestureDetector(
              excludeFromSemantics: true, // the Semantics below says it, with its label
              onLongPressStart: widget.onSpeakHold == null
                  ? null
                  : (_) {
                      _holding = true;
                      _armed = false;
                      widget.onSpeakHold!();
                    },
              onLongPressMoveUpdate: (d) {
                if (!_holding) return;
                final armed = d.offsetFromOrigin.dx < -voiceDiscardDistance;
                if (armed == _armed) return;
                _armed = armed;
                widget.onSpeakSlide?.call(armed);
              },
              onLongPressEnd: (_) {
                if (!_holding) return;
                _holding = false;
                widget.onSpeakLetGo?.call();
              },
              onLongPressCancel: () {
                if (!_holding) return;
                _holding = false;
                widget.onSpeakSlide?.call(true);
                widget.onSpeakLetGo?.call();
              },
              // No tooltip: its own long press would take the hold. A screen reader cannot hold, so its long press
              // starts a recording to the agent that ends with Send, as a tap does.
              child: Semantics(
                button: true,
                enabled: widget.speakEnabled,
                label: context.l10n.speak,
                onTap: widget.onSpeakTap,
                onLongPressHint: widget.speakHint,
                onLongPress: widget.speakHint == null ? null : widget.onSpeakDirect,
                excludeSemantics: true,
                child: _micButton(c),
              ),
            ),
        ],
      ),
    );
  }

  Widget _micButton(SbColors c) => IconButton(
    key: const Key('dock-speak'),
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
  );
}
