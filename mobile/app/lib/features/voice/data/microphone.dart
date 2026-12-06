import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../domain/wav.dart';

/// The microphone, as Speak needs it: asked for once, then a stream of 16 kHz mono 16-bit PCM while held.
abstract interface class Microphone {
  /// Whether the app may use it; with [ask], the platform asks the person (the first hold).
  Future<bool> permission({bool ask = true});

  /// Starts recording: 16-bit little-endian PCM at 16 kHz, mono.
  Future<Stream<Uint8List>> start();

  /// Stops; the stream ends.
  Future<void> stop();

  /// Whether the device has a microphone at all: asked when it is refused or does not start, to say which.
  Future<bool> hasDevice();

  Future<void> dispose();
}

/// The `record` package's stream on every platform: iOS and Android natively, the web through an AudioWorklet (which
/// resamples for us), Linux through parecord. A platform that gives another rate or more channels says so
/// (`setOnConfigChanged`), and the samples are converted here ([Pcm16Converter]).
class RecordMicrophone implements Microphone {
  RecordMicrophone() : _recorder = AudioRecorder();

  final AudioRecorder _recorder;
  static const _asked = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: voiceSampleRate,
    numChannels: 1,
    autoGain: true,
    echoCancel: true,
    noiseSuppress: true,
  );

  @override
  Future<bool> permission({bool ask = true}) => _recorder.hasPermission(request: ask);

  @override
  Future<Stream<Uint8List>> start() async {
    var converter = Pcm16Converter(fromRate: voiceSampleRate);
    await _recorder.setOnConfigChanged((given) {
      converter = Pcm16Converter(fromRate: given.sampleRate, channels: given.numChannels);
    });
    final stream = await _recorder.startStream(_asked);
    return stream.map((chunk) => converter.add(chunk));
  }

  @override
  Future<void> stop() async {
    await _recorder.stop();
  }

  @override
  Future<bool> hasDevice() async {
    try {
      return (await _recorder.listInputDevices()).isNotEmpty;
    } on Object {
      return true; // it cannot say: the other words, not "no microphone"
    }
  }

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// The device's microphone (a test gives a fake one).
final microphoneProvider = Provider<Microphone>((ref) {
  final mic = RecordMicrophone();
  ref.onDispose(() => unawaited(mic.dispose()));
  return mic;
});
