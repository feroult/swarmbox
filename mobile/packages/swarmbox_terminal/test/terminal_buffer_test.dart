import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox_terminal/swarmbox_terminal.dart';

void main() {
  test('a replay starts a fresh terminal of the PTY\'s size, and tells its listeners', () {
    final b = TerminalBuffer()..write(utf8.encode('old text'));
    var heard = 0;
    b.addListener(() => heard++);
    b.reset(52, 41);
    expect((b.cols, b.rows, heard, b.generation), (52, 41, 1, 1));
    expect(b.lineText(0), '');
  });

  test('a character cut between two writes arrives whole', () {
    final b = TerminalBuffer()..reset(40, 6);
    final bytes = utf8.encode('● done ✻');
    b
      ..write(bytes.sublist(0, 1))
      ..write(bytes.sublist(1, 9))
      ..write(bytes.sublist(9));
    expect(b.lineText(0), '● done ✻');
  });

  test('colours and moves are the emulator\'s: only the text is read back', () {
    final b = TerminalBuffer()..reset(40, 6);
    b.write(utf8.encode('\x1b[32m140 passed\x1b[0m\r\n\x1b[1mnext\x1b[0m\x1b[1;5HXX'));
    expect([b.lineText(0), b.lineText(1)], ['140 XXssed', 'next']);
  });

  test('the history scrolls above the screen, and the screen is its last rows', () {
    final b = TerminalBuffer()..reset(20, 3);
    b.write(utf8.encode(List.generate(8, (i) => 'line $i').join('\r\n')));
    expect(b.lineCount, 8);
    expect(b.screenLines, ['line 5', 'line 6', 'line 7']);
    expect(b.lineText(0), 'line 0');
  });

  test('a full-screen program is told by its alternate screen', () {
    final b = TerminalBuffer()..reset(20, 3);
    b.write(utf8.encode('\x1b[?1049hvim'));
    expect(b.altScreen, isTrue);
    b.write(utf8.encode('\x1b[?1049l'));
    expect(b.altScreen, isFalse);
  });

  test('another size of the PTY resizes it in place', () {
    final b = TerminalBuffer()..reset(20, 3);
    final gen = b.generation;
    b.resize(30, 10);
    expect((b.cols, b.rows, b.generation), (30, 10, gen));
  });
}
