import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/voice/domain/wav.dart';

Uint8List _pcm(List<int> samples) {
  final data = ByteData(samples.length * 2);
  for (final (i, s) in samples.indexed) {
    data.setInt16(i * 2, s, Endian.little);
  }
  return data.buffer.asUint8List();
}

List<int> _samples(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  return [for (var i = 0; i < pcm.length ~/ 2; i++) data.getInt16(i * 2, Endian.little)];
}

void main() {
  test('a WAV: the 44-byte RIFF header of 16 kHz mono 16-bit, then the samples', () {
    final wav = wavOf(_pcm([1, -1, 300]));
    final h = ByteData.sublistView(wav);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(h.getUint32(4, Endian.little), 36 + 6);
    expect(String.fromCharCodes(wav.sublist(8, 16)), 'WAVEfmt ');
    expect(h.getUint16(20, Endian.little), 1, reason: 'PCM');
    expect(h.getUint16(22, Endian.little), 1, reason: 'mono');
    expect(h.getUint32(24, Endian.little), 16000);
    expect(h.getUint32(28, Endian.little), 32000);
    expect(h.getUint16(32, Endian.little), 2);
    expect(h.getUint16(34, Endian.little), 16);
    expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
    expect(h.getUint32(40, Endian.little), 6);
    expect(_samples(wav.sublist(44)), [1, -1, 300]);
  });

  test('16 kHz mono passes as it is, and a chunk that ends mid-sample waits for the rest', () {
    final c = Pcm16Converter(fromRate: 16000);
    final pcm = _pcm([10, 20, 30]);
    expect(_samples(c.add(pcm.sublist(0, 3))), [10]);
    expect(_samples(c.add(pcm.sublist(3))), [20, 30]);
  });

  test('a browser\'s 48 kHz stereo becomes 16 kHz mono: channels averaged, three samples to one', () {
    final c = Pcm16Converter(fromRate: 48000, channels: 2);
    // Frames (left, right): the mono samples are 100, 200, 300, then 400, 500, 600.
    final out = _samples(c.add(_pcm([50, 150, 200, 200, 300, 300, 400, 400, 500, 500, 600, 600])));
    expect(out, [200, 500]);
  });

  test('44.1 kHz: the length follows the rate across chunks', () {
    final c = Pcm16Converter(fromRate: 44100);
    var n = 0;
    for (var i = 0; i < 10; i++) {
      n += c.add(_pcm(List.filled(4410, 1000))).length ~/ 2;
    }
    expect(n, closeTo(16000, 2));
  });

  test('the level: silence is 0, full scale is 1', () {
    expect(levelOf(_pcm(List.filled(100, 0))), 0);
    expect(levelOf(_pcm(List.filled(100, 32767))), closeTo(1, 0.01));
    expect(levelOf(_pcm(List.filled(100, 300))), inInclusiveRange(0.1, 0.4));
  });
}
