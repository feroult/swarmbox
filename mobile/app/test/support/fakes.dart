import 'dart:async';
import 'dart:typed_data';

import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/core/security/step_up.dart';
import 'package:swarmbox/features/voice/data/microphone.dart';

/// The platform's step-up, faked: a biometric that answers [passes], or (with [kind] confirm) the screen's sheet.
class FakeStepUp implements StepUp {
  FakeStepUp({this.kind_ = StepUpKind.biometric, this.passes = true});

  // ignore: non_constant_identifier_names
  final StepUpKind kind_;
  bool passes;

  /// The reasons the biometric was asked with.
  final List<String> asked = [];

  @override
  Future<StepUpKind> kind() async => kind_;

  @override
  Future<bool> biometric(String reason) async {
    asked.add(reason);
    return passes;
  }
}

/// A microphone that gives what a test feeds it: [allowed] or not, and the chunks of [feed] while recording.
class FakeMicrophone implements Microphone {
  FakeMicrophone({this.allowed = true, this.device = true});

  bool allowed;

  /// Whether the device has a microphone; without one, it is refused.
  bool device;

  /// The asks for permission.
  int asked = 0;
  bool recording = false;
  StreamController<Uint8List>? _audio;

  @override
  Future<bool> permission({bool ask = true}) async {
    if (ask) asked++;
    return allowed && device;
  }

  @override
  Future<bool> hasDevice() async => device;

  @override
  Future<Stream<Uint8List>> start() async {
    recording = true;
    _audio = StreamController<Uint8List>();
    return _audio!.stream;
  }

  /// [seconds] of a tone at half scale, 16 kHz mono 16-bit.
  void feed({double seconds = 1}) {
    final n = (16000 * seconds).round();
    final data = ByteData(n * 2);
    for (var i = 0; i < n; i++) {
      data.setInt16(i * 2, i.isEven ? 16000 : -16000, Endian.little);
    }
    _audio?.add(data.buffer.asUint8List());
  }

  @override
  Future<void> stop() async {
    recording = false;
    unawaited(_audio?.close());
    _audio = null;
  }

  @override
  Future<void> dispose() async {}
}

/// The haptics a test felt, in order; [available] false is a device without them (the web).
final class RecordingHaptics implements HapticEngine {
  RecordingHaptics({this.available = true});

  @override
  final bool available;

  final List<SbHaptic> played = [];

  @override
  void play(SbHaptic kind) => played.add(kind);
}
