/// What happened to a recording, as the line above the dock says it (ux §5: inline states, never dialogs).
enum SpeechOutcome {
  /// The box heard words and sent them to the sysop.
  sent,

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
  const SpeechRecording({required this.elapsed, required this.levels, this.discarding = false});

  final Duration elapsed;

  /// The microphone's last levels, 0 to 1, oldest first.
  final List<double> levels;

  /// The finger slid left: letting go discards.
  final bool discarding;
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
  const SpeechUndo({required this.text, this.agentHint});

  final String text;
  final String? agentHint;
}

/// Low-confidence or risky transcription: populates the dock text field for human review.
final class SpeechReview extends Speech {
  const SpeechReview({required this.text, this.agentHint});

  final String text;
  final String? agentHint;
}
