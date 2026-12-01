import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/domain/agent_card.dart';
import '../../voice/application/speak_controller.dart';
import '../../voice/domain/speech.dart';
import '../application/sysop_home_provider.dart';
import 'command_words.dart';

/// The dock of the sysop's screens, wired (ux §4, §5): the capsule sends what you type as a goal (the pointed agent,
/// or [agentHint], as its hint), Stop stops the live goal, Speak is held to talk. What happens shows in one line above
/// it, never in a dialog: sending, why it failed, why a control is disabled, and while Speak is held, screen 02's
/// panel.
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
  });

  final String placeholder;

  /// The placeholder while an agent is pointed at: shorter, as its chip takes most of the capsule.
  final String? targetPlaceholder;

  /// The agent pointed at: the chip in the capsule.
  final AgentCard? target;
  final VoidCallback? onClearTarget;

  /// The agent what you say is about, when it is not the pointed one (the Lens's).
  final String? agentHint;

  /// A goal is live: Stop shows.
  final bool showStop;
  final bool speakWithLabel;

  @override
  ConsumerState<SysopDock> createState() => _SysopDockState();
}

class _SysopDockState extends ConsumerState<SysopDock> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;
  String? _failure;
  String? _why; // why a disabled control is disabled, after a tap on it

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  String? get _hint => widget.agentHint ?? ref.read(sysopHomeProvider)?.pointed?.agentId;

  Future<void> _submit(String text) async {
    if (_sending || text.trim().isEmpty) return;
    setState(() {
      _sending = true;
      _failure = _why = null;
    });
    try {
      await ref.read(sysopCommandsProvider).sendGoal(text, agentHint: _hint);
      _text.clear();
    } on CommandFailure catch (f) {
      if (mounted) _failure = context.failureWords(f.kind);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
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
    final target = widget.target == null ? null : SbTarget(sprite: widget.target!.sprite, name: widget.target!.title);

    // The one line above the dock: what Speak did, else what was sent, else why nothing can be.
    final (String?, Color?) line = switch (speech) {
      SpeechAsking() || SpeechRecording() || SpeechIdle() => (null, null),
      SpeechSending() => (l10n.sending, c.textDim),
      SpeechDone(:final outcome) => (
        outcome == SpeechOutcome.denied
            ? '${l10n.voiceOutcome(outcome.name)}. ${l10n.voiceDeniedHow}'
            : l10n.voiceOutcome(outcome.name),
        outcome == SpeechOutcome.sent || outcome == SpeechOutcome.discarded || outcome == SpeechOutcome.tooShort
            ? c.textDim
            : c.danger,
      ),
    };
    final (text, color) = line.$1 != null
        ? line
        : _sending
        ? (l10n.sending, c.textDim)
        : _failure != null
        ? (_failure, c.danger)
        : _why != null
        ? (_why, c.textDim)
        : unable != null
        ? (context.unableWords(unable), c.textDim)
        : (null, null);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (speech case SpeechRecording(:final elapsed, :final levels, :final discarding))
          SbVoicePanel(
            label: discarding ? l10n.voiceDiscarding : l10n.voiceListening,
            time: l10n.voiceTime(elapsed.inMinutes, (elapsed.inSeconds % 60).toString().padLeft(2, '0')),
            hint: l10n.voiceHint,
            target: target,
            levels: levels,
            discarding: discarding,
          )
        else if (text != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              text, // mono 11.5/16: a line of state
              key: const Key('dock-line'),
              style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: color),
            ),
          ),
        SbDock(
          placeholder: target == null ? widget.placeholder : (widget.targetPlaceholder ?? widget.placeholder),
          target: target,
          onClearTarget: widget.onClearTarget,
          controller: _text,
          focusNode: _focus,
          sendLabel: l10n.dockSend,
          onSubmit: unable != null || _sending ? null : _submit,
          stopLabel: widget.showStop ? l10n.stop : null,
          onStop: unable != null ? null : _stop,
          speakLabel: l10n.speak,
          speakWithLabel: widget.speakWithLabel,
          speakEnabled: speakUnable == null,
          recording: speech is SpeechRecording,
          // A screen reader cannot hold: its tap starts, and its next tap sends.
          onSpeak: speakUnable != null
              ? () => setState(() => _why = context.unableWords(speakUnable))
              : () => speech is SpeechRecording ? speak.release() : speak.press(agentHint: _hint),
          onSpeakStart: () {
            setState(() => _failure = _why = null);
            speak.press(agentHint: _hint);
          },
          onSpeakSlide: (discarding) => speak.slide(discarding: discarding),
          onSpeakEnd: speak.release,
        ),
      ],
    );
  }
}
