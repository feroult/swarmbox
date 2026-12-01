import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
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

/// How many levels the wave keeps.
const speechLevels = 13;

/// Speak (screen 02; sysop-first-design §11): hold to record, release to send, slide left to discard. The recording
/// is 16 kHz mono 16-bit PCM, wrapped as WAV here, at most [voiceMaxLength] (it sends by itself then).
final speakProvider = NotifierProvider<SpeakController, Speech>(SpeakController.new);

class SpeakController extends Notifier<Speech> {
  bool _held = false;
  String? _hint;
  BytesBuilder _pcm = BytesBuilder(copy: false);
  final List<double> _levels = [];
  StreamSubscription<Uint8List>? _audio;
  Timer? _ticker;
  Timer? _clear;
  int _ticks = 0;
  bool _discarding = false;

  @override
  Speech build() {
    ref.onDispose(() {
      _ticker?.cancel();
      _clear?.cancel();
      unawaited(_audio?.cancel());
      if (_held) unawaited(_mic.stop());
    });
    return const SpeechIdle();
  }

  Microphone get _mic => ref.read(microphoneProvider);

  /// Speak is pressed: ask for the microphone the first time, then record. [agentHint]: the pointed agent.
  Future<void> press({String? agentHint}) async {
    if (state is SpeechRecording || state is SpeechSending || state is SpeechAsking) return;
    _clear?.cancel();
    _held = true;
    _hint = agentHint;
    state = const SpeechAsking();
    var prompted = false;
    try {
      if (!await _mic.permission(ask: false)) {
        prompted = true; // the platform asks the person now (the first hold)
        if (!await _mic.permission()) {
          _held = false;
          return _done(SpeechOutcome.denied);
        }
      }
    } on Object {
      _held = false;
      return _done(SpeechOutcome.micError);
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
      return _done(SpeechOutcome.micError);
    }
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

  Duration get _elapsed => speechTick * _ticks;

  void _show() => state = SpeechRecording(elapsed: _elapsed, levels: List.of(_levels), discarding: _discarding);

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
    if (discard || _discarding) return _done(SpeechOutcome.discarded);
    if (elapsed < speechMinimum) return _done(SpeechOutcome.tooShort);
    final link = ref.read(boxLinkProvider);
    if (link == null) return _done(SpeechOutcome.failed);
    state = const SpeechSending();
    try {
      final result = await link.sendVoice(wavOf(_pcm.takeBytes()), agentHint: _hint);
      _done(switch (result.state) {
        wire.VoiceState.sent => SpeechOutcome.sent,
        wire.VoiceState.nothingHeard => SpeechOutcome.nothingHeard,
        wire.VoiceState.noListener => SpeechOutcome.noListener,
        wire.VoiceState.busy => SpeechOutcome.busy,
        wire.VoiceState.busDown => SpeechOutcome.busDown,
        wire.VoiceState.unknown => result.ok ? SpeechOutcome.sent : SpeechOutcome.failed,
      });
    } on LinkRefusal catch (r) {
      _done(switch (r.code) {
        'voice_unavailable' => SpeechOutcome.unavailable,
        'sysop_down' => SpeechOutcome.noListener,
        'busy' || 'busy_tab' => SpeechOutcome.busy,
        _ => SpeechOutcome.failed,
      });
    }
  }

  void _done(SpeechOutcome outcome) {
    state = SpeechDone(outcome);
    _clear?.cancel();
    _clear = Timer(outcome == SpeechOutcome.denied ? speechDeniedShown : speechShown, () {
      if (state is SpeechDone) state = const SpeechIdle();
    });
  }
}
