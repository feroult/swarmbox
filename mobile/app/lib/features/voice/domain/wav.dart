import 'dart:math';
import 'dart:typed_data';

/// What the box's voice route takes (sysop-first-design §11): WAV, 16 kHz, mono, 16-bit.
const voiceSampleRate = 16000;

/// The longest recording: 60 s (under the box's 2 MB: 60 s × 32 000 bytes = 1.92 MB).
const voiceMaxLength = Duration(seconds: 60);

/// [pcm] (16-bit little-endian samples) wrapped as a WAV file: the 44-byte RIFF header, then the samples.
Uint8List wavOf(Uint8List pcm, {int sampleRate = voiceSampleRate, int channels = 1}) {
  final header = ByteData(44);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      header.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  const bytesPerSample = 2;
  ascii(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little); // the fmt chunk's size
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * channels * bytesPerSample, Endian.little); // bytes a second
  header.setUint16(32, channels * bytesPerSample, Endian.little); // bytes a frame
  header.setUint16(34, 16, Endian.little); // bits a sample
  ascii(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);
  return Uint8List.fromList([...header.buffer.asUint8List(), ...pcm]);
}

/// Turns the microphone's 16-bit PCM, at whatever rate and channels the platform gave (a browser may give 48 kHz
/// stereo), into 16 kHz mono, chunk by chunk: the channels are averaged, and each output sample is the mean of the input
/// samples it covers (a box filter, enough against aliasing for speech). A chunk may end mid-frame; the rest waits.
class Pcm16Converter {
  Pcm16Converter({required this.fromRate, this.channels = 1, this.toRate = voiceSampleRate})
    : assert(fromRate > 0 && channels > 0),
      _step = fromRate / toRate;

  final int fromRate;
  final int channels;
  final int toRate;
  final double _step;

  final List<int> _carry = []; // the bytes of a frame not complete yet
  final List<int> _pending = []; // mono samples not yet used up
  double _pos = 0; // where the next output sample starts in [_pending]

  bool get passthrough => fromRate == toRate && channels == 1;

  /// The 16 kHz mono samples [bytes] completes.
  Uint8List add(Uint8List bytes) {
    final frame = 2 * channels;
    final all = _carry.isEmpty ? bytes : Uint8List.fromList([..._carry, ...bytes]);
    final whole = all.length - all.length % frame;
    _carry
      ..clear()
      ..addAll(all.sublist(whole));
    if (passthrough) return Uint8List.sublistView(all, 0, whole);
    final data = ByteData.sublistView(all, 0, whole);
    for (var at = 0; at < whole; at += frame) {
      var sum = 0;
      for (var ch = 0; ch < channels; ch++) {
        sum += data.getInt16(at + ch * 2, Endian.little);
      }
      _pending.add(sum ~/ channels);
    }
    final out = <int>[];
    while (_pos + _step <= _pending.length) {
      final from = _pos.floor();
      final to = max(from + 1, (_pos + _step).ceil()).clamp(from + 1, _pending.length);
      var sum = 0;
      for (var i = from; i < to; i++) {
        sum += _pending[i];
      }
      out.add(sum ~/ (to - from));
      _pos += _step;
    }
    final used = min(_pos.floor(), _pending.length);
    _pending.removeRange(0, used);
    _pos -= used;
    final result = ByteData(out.length * 2);
    for (var i = 0; i < out.length; i++) {
      result.setInt16(i * 2, out[i], Endian.little);
    }
    return result.buffer.asUint8List();
  }
}

/// How loud [pcm] (16-bit little-endian mono) is, 0 (silence) to 1 (full scale), on a decibel scale from −50 dBFS: what
/// the wave of screen 02 draws.
double levelOf(Uint8List pcm) {
  final n = pcm.length ~/ 2;
  if (n == 0) return 0;
  final data = ByteData.sublistView(pcm);
  var sum = 0.0;
  for (var i = 0; i < n; i++) {
    final v = data.getInt16(i * 2, Endian.little) / 32768;
    sum += v * v;
  }
  final rms = sqrt(sum / n);
  if (rms <= 0) return 0;
  final db = 20 * log(rms) / ln10;
  return ((db + 50) / 50).clamp(0.0, 1.0);
}
