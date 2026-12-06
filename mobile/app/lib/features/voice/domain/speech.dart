/// What happened to a recording, as the line above the dock says it (ux §5: inline states, never dialogs).
enum SpeechOutcome {
  /// The box heard words and sent them to the sysop.
  sent,

  /// The words went straight to the agent's terminal (the Lens's direct speak).
  sentToAgent,

  /// The box heard nothing it could write down: nothing was sent.
  nothingHeard,

  /// Nobody is listening: the sysop is not running.
  noListener,

  /// The sysop is busy.
  busy,

  /// The box's bus is down.
  busDown,

  /// The box has no voice service.
  unavailable,

  /// Speak was tapped, not held.
  tooShort,

  /// Slid away: discarded, nothing sent.
  discarded,

  /// The microphone was refused.
  denied,

  /// This device has no microphone.
  noMicrophone,

  /// Speaking straight to an agent needs the box to write the words down first (`voice.transcribe`), and it cannot.
  noDirect,

  /// The microphone did not start.
  micError,

  /// The recording did not reach the box.
  failed,
}

/// Speak, from press to the box's answer (screen 02).
sealed class Speech {
  const Speech();
}

/// Nothing going on.
final class SpeechIdle extends Speech {
  const SpeechIdle();
}

/// Asking the platform for the microphone (the first hold).
final class SpeechAsking extends Speech {
  const SpeechAsking();
}

/// Recording while Speak is held.
final class SpeechRecording extends Speech {
  const SpeechRecording({
    required this.elapsed,
    required this.levels,
    this.discarding = false,
    this.held = false,
    this.direct = false,
  });

  final Duration elapsed;

  /// The microphone's last levels, 0 to 1, oldest first.
  final List<double> levels;

  /// The finger slid left: letting go discards.
  final bool discarding;

  /// Speak is held (a long press): letting go sends. Otherwise it was tapped, and Send or Discard ends it.
  final bool held;

  /// The words go straight to the agent ([SpeakController.press]'s `direct`), not through the sysop.
  final bool direct;
}

/// The recording is on its way to the box.
final class SpeechSending extends Speech {
  const SpeechSending();
}

/// The box answered, or it did not go: what the line says for a few seconds.
/// When [canRetry] is true, the recorded WAV is retained in memory so the user can retry with a fresh signature.
final class SpeechDone extends Speech {
  const SpeechDone(this.outcome, {this.canRetry = false});

  final SpeechOutcome outcome;
  final bool canRetry;
}

/// High-confidence transcription preview: auto-sends after 2 s unless the user taps Undo.
final class SpeechUndo extends Speech {
  const SpeechUndo({required this.text, this.agentHint, this.direct = false});

  final String text;
  final String? agentHint;

  /// The words are for the agent's terminal, not the sysop.
  final bool direct;
}

/// Low-confidence or risky transcription: populates the dock text field for human review.
final class SpeechReview extends Speech {
  const SpeechReview({required this.text, this.agentHint, this.direct = false});

  final String text;
  final String? agentHint;

  /// The words are for the agent's terminal, not the sysop.
  final bool direct;
}
