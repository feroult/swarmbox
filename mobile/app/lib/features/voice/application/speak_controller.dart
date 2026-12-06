import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/feedback/haptics.dart';
import '../data/microphone.dart';
import '../domain/speech.dart';
import '../domain/wav.dart';

/// How often the time and the wave move while recording.
const speechTick = Duration(milliseconds: 100);

/// A press shorter than this is a tap: nothing is sent, and the line says to hold.
const speechMinimum = Duration(milliseconds: 400);

/// How long an outcome stays above the dock; a refused microphone stays longer, with how to allow it.
const speechShown = Duration(seconds: 4);
const speechDeniedShown = Duration(seconds: 10);

/// How many levels the wave keeps: one bar each, the newest on the right.
const speechLevels = 24;

/// How long the high-confidence Undo bar stays before auto-sending.
const speechUndoWindow = Duration(seconds: 2);

/// Minimum Whisper confidence for auto-send with 2 s Undo (below this, populate dock for review).
const speechHighConfidence = 0.85;

/// Speak (screen 02; sysop-first-design §11): hold to record, release to send, slide left to discard. The recording
/// is 16 kHz mono 16-bit PCM, wrapped as WAV here, at most [voiceMaxLength] (it sends by itself then).
///
/// Retained WAV bytes stay in memory until confirmed by the box, so failures offer a Retry action (each retry generates
/// a fresh signed request via [BoxLink]). When the box advertises `voice.transcribe`, high-confidence non-risky
/// transcripts show a 2 s Undo bar before sending, while low-confidence or risky ones populate the dock for review.
///
/// Spoken **direct** (the Lens's long press on its mic, or its Direct mode), the words go straight to that agent's
/// terminal: the box writes them down (`voice.transcribe`), and they are typed into the tab after the same Undo bar.
/// The recording starts and stops with a haptic tick.
final speakProvider = NotifierProvider<SpeakController, Speech>(SpeakController.new);

class SpeakController extends Notifier<Speech> {
  bool _held = false;
  String? _hint;
  BytesBuilder _pcm = BytesBuilder(copy: false);
  Uint8List? _pendingWav;
  String? _pendingHint;
  final List<double> _levels = [];
  StreamSubscription<Uint8List>? _audio;
  Timer? _ticker;
  Timer? _clear;
  Timer? _undoTimer;
  int _ticks = 0;
  bool _discarding = false;
  bool _heldDown = false;
  bool _direct = false;
  bool _pendingDirect = false;

  /// Whether a failed recording's WAV buffer is retained in memory for retry.
  bool get hasPendingAudio => _pendingWav != null;

  @override
  Speech build() {
    ref.onDispose(() {
      _ticker?.cancel();
      _clear?.cancel();
      _undoTimer?.cancel();
      unawaited(_audio?.cancel());
      if (_held) unawaited(_used?.stop()); // the microphone kept: no Ref while disposing
    });
    return const SpeechIdle();
  }

  /// The microphone, read when Speak is first used (never just because the dock is shown).
  Microphone get _mic {
    final mic = ref.read(microphoneProvider);
    _used = mic;
    return mic;
  }

  Microphone? _used;

  /// Speak is pressed: ask for the microphone the first time, then record. [agentHint]: the pointed agent. [held]: a
  /// long press, which sends when it is let go ([release]); a tap records until Send. [direct]: the words go straight
  /// to [agentHint]'s terminal, not through the sysop.
  Future<void> press({String? agentHint, bool held = false, bool direct = false}) async {
    if (state is SpeechRecording || state is SpeechSending || state is SpeechAsking) return;
    _clear?.cancel();
    _undoTimer?.cancel();
    _pendingWav = null;
    _pendingHint = null;
    _held = true;
    _heldDown = held;
    _hint = agentHint;
    _direct = direct && agentHint != null;
    state = const SpeechAsking();
    var prompted = false;
    try {
      if (!await _mic.permission(ask: false)) {
        prompted = true; // the platform asks the person now (the first hold)
        if (!await _mic.permission()) {
          _held = false;
          return _done(await _mic.hasDevice() ? SpeechOutcome.denied : SpeechOutcome.noMicrophone);
        }
      }
    } on Object {
      _held = false;
      return _done(await _noDevice() ? SpeechOutcome.noMicrophone : SpeechOutcome.micError);
    }
    if (!_held) {
      // Let go while the platform asked: that was the question, not a recording. Without a question, it was a tap.
      if (prompted) {
        state = const SpeechIdle();
      } else {
        _done(SpeechOutcome.tooShort);
      }
      return;
    }
    final Stream<Uint8List> audio;
    try {
      audio = await _mic.start();
    } on Object {
      _held = false;
      return _done(await _noDevice() ? SpeechOutcome.noMicrophone : SpeechOutcome.micError);
    }
    ref.read(hapticsProvider).medium(); // the tick of the start: it listens now
    _pcm = BytesBuilder(copy: false);
    _levels.clear();
    _ticks = 0;
    _discarding = false;
    _audio = audio.listen((chunk) {
      _pcm.add(chunk);
      _levels.add(levelOf(chunk));
      if (_levels.length > speechLevels) _levels.removeAt(0);
    });
    _ticker = Timer.periodic(speechTick, (_) {
      _ticks++;
      if (_elapsed >= voiceMaxLength) {
        unawaited(release());
      } else {
        _show();
      }
    });
    if (!_held) return release(); // let go while it started
    _show();
  }

  Future<bool> _noDevice() async {
    try {
      return !await _mic.hasDevice();
    } on Object {
      return false;
    }
  }

  Duration get _elapsed => speechTick * _ticks;

  void _show() => state = SpeechRecording(
    elapsed: _elapsed,
    levels: List.of(_levels),
    discarding: _discarding,
    held: _heldDown,
    direct: _direct,
  );

  /// The finger slid past the discard distance (or came back).
  void slide({required bool discarding}) {
    _discarding = discarding;
    if (state is SpeechRecording) _show();
  }

  /// Speak is let go: send what was recorded, or [discard] it.
  Future<void> release({bool discard = false}) async {
    _held = false;
    if (state is! SpeechRecording) return;
    _ticker?.cancel();
    final elapsed = _elapsed;
    final audio = _audio;
    _audio = null;
    unawaited(audio?.cancel()); // the stream ends with the microphone; its last instant is not missed
    await _mic.stop();
    ref.read(hapticsProvider).light(); // the tick of the stop
    if (discard || _discarding) return _done(SpeechOutcome.discarded);
    if (elapsed < speechMinimum) return _done(SpeechOutcome.tooShort);
    // Retain WAV bytes in memory until confirmed by the box so failures offer Retry.
    _pendingWav = wavOf(_pcm.takeBytes());
    _pendingHint = _hint;
    _pendingDirect = _direct;
    await _dispatchPending();
  }

  /// Retries sending the retained WAV recording with a fresh signed request via [BoxLink].
  Future<void> retry() async {
    if (_pendingWav == null || state is SpeechSending || state is SpeechRecording) return;
    await _dispatchPending();
  }

  /// Cancels the 2 s Undo auto-send and moves the transcript to the dock text field for review.
  void undo() {
    final current = state;
    if (current is! SpeechUndo) return;
    _undoTimer?.cancel();
    _undoTimer = null;
    state = SpeechReview(text: current.text, agentHint: current.agentHint, direct: current.direct);
  }

  /// Called by [SysopDock] once it has populated the text field from [SpeechReview].
  void acknowledgeReview() {
    if (state is SpeechReview) state = const SpeechIdle();
  }

  /// Clears any retained audio and returns to idle.
  void dismissRetry() {
    _pendingWav = null;
    _pendingHint = null;
    _clear?.cancel();
    if (state is SpeechDone) state = const SpeechIdle();
  }

  Future<void> _dispatchPending() async {
    final wav = _pendingWav;
    if (wav == null) return;
    final link = ref.read(boxLinkProvider);
    if (link == null) return _done(SpeechOutcome.failed, canRetry: true);
    final transcribes = link.capabilities.contains('voice.transcribe');
    if (_pendingDirect && !transcribes) {
      _pendingWav = null;
      _pendingHint = null;
      return _done(SpeechOutcome.noDirect);
    }
    state = const SpeechSending();
    if (transcribes) {
      await _transcribePreview(link, wav, agentHint: _pendingHint, direct: _pendingDirect);
    } else {
      await _sendDirect(link, wav, agentHint: _pendingHint);
    }
  }

  Future<void> _transcribePreview(BoxLink link, Uint8List wav, {String? agentHint, bool direct = false}) async {
    try {
      final result = await link.transcribeVoice(wav, agentHint: agentHint);
      if (result.state == wire.VoiceTranscribeState.nothingHeard || !result.ok || result.text.trim().isEmpty) {
        _pendingWav = null;
        _pendingHint = null;
        _done(SpeechOutcome.nothingHeard);
        return;
      }
      final text = result.text.trim();
      _pendingWav = null;
      _pendingHint = null;
      if (result.confidence >= speechHighConfidence && !result.riskyHint) {
        state = SpeechUndo(text: text, agentHint: agentHint, direct: direct);
        _undoTimer?.cancel();
        _undoTimer = Timer(speechUndoWindow, () => unawaited(_commitUndo(text, agentHint: agentHint, direct: direct)));
      } else {
        state = SpeechReview(text: text, agentHint: agentHint, direct: direct);
      }
    } on LinkRefusal catch (r) {
      final outcome = _outcomeForCode(r.code);
      final retryable = outcome != SpeechOutcome.unavailable;
      if (!retryable) {
        _pendingWav = null;
        _pendingHint = null;
      }
      _done(outcome, canRetry: retryable);
    }
  }

  Future<void> _commitUndo(String text, {String? agentHint, bool direct = false}) async {
    if (state is! SpeechUndo) return;
    final link = ref.read(boxLinkProvider);
    if (link == null) {
      state = SpeechReview(text: text, agentHint: agentHint, direct: direct);
      return;
    }
    state = const SpeechSending();
    try {
      if (direct && agentHint != null) {
        await link.send(agentHint, input: false, text: text);
        _done(SpeechOutcome.sentToAgent);
      } else {
        await link.sendGoal(text, agentHint: agentHint);
        _done(SpeechOutcome.sent);
      }
    } on LinkRefusal {
      // Keep the transcribed words in the dock field if sending them failed.
      state = SpeechReview(text: text, agentHint: agentHint, direct: direct);
    }
  }

  Future<void> _sendDirect(BoxLink link, Uint8List wav, {String? agentHint}) async {
    try {
      final result = await link.sendVoice(wav, agentHint: agentHint);
      final outcome = switch (result.state) {
        wire.VoiceState.sent => SpeechOutcome.sent,
        wire.VoiceState.nothingHeard => SpeechOutcome.nothingHeard,
        wire.VoiceState.noListener => SpeechOutcome.noListener,
        wire.VoiceState.busy => SpeechOutcome.busy,
        wire.VoiceState.busDown => SpeechOutcome.busDown,
        wire.VoiceState.unknown => result.ok ? SpeechOutcome.sent : SpeechOutcome.failed,
      };
      final retryable =
          outcome == SpeechOutcome.busy ||
          outcome == SpeechOutcome.busDown ||
          outcome == SpeechOutcome.noListener ||
          outcome == SpeechOutcome.failed;
      if (!retryable) {
        _pendingWav = null;
        _pendingHint = null;
      }
      _done(outcome, canRetry: retryable);
    } on LinkRefusal catch (r) {
      final outcome = _outcomeForCode(r.code);
      final retryable = outcome != SpeechOutcome.unavailable;
      if (!retryable) {
        _pendingWav = null;
        _pendingHint = null;
      }
      _done(outcome, canRetry: retryable);
    }
  }

  static SpeechOutcome _outcomeForCode(String code) => switch (code) {
    'voice_unavailable' => SpeechOutcome.unavailable,
    'sysop_down' => SpeechOutcome.noListener,
    'busy' || 'busy_tab' => SpeechOutcome.busy,
    _ => SpeechOutcome.failed,
  };

  void _done(SpeechOutcome outcome, {bool canRetry = false}) {
    state = SpeechDone(outcome, canRetry: canRetry);
    _clear?.cancel();
    if (!canRetry) {
      _clear = Timer(outcome == SpeechOutcome.denied ? speechDeniedShown : speechShown, () {
        if (state is SpeechDone) state = const SpeechIdle();
      });
    }
  }
}
