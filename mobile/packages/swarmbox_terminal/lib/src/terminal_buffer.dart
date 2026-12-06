import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:xterm/xterm.dart' as x;

/// How many lines a phone keeps above the screen (implementation/04: 5 000 by default).
const defaultTerminalScrollback = 5000;

/// The emulator the box's terminal stream is written into: [reset] at each replay (a fresh terminal of the PTY's size),
/// [write] for the bytes, [resize] when the PTY takes another size. Its listeners hear a [reset] (a new emulator: a
/// surface rebuilds on it); the emulator's own repaints reach the surface directly.
class TerminalBuffer extends ChangeNotifier {
  TerminalBuffer({this.scrollback = defaultTerminalScrollback}) : _terminal = x.Terminal(maxLines: scrollback);

  final int scrollback;
  x.Terminal _terminal;
  Sink<List<int>>? _decoder;
  bool _disposed = false;

  /// How many times it was [reset]: a surface keys its view on it.
  int generation = 0;

  /// The emulator now (for the surface of this package).
  x.Terminal get terminal => _terminal;

  int get cols => _terminal.viewWidth;
  int get rows => _terminal.viewHeight;

  /// Whether a full-screen program (an editor, a TUI) is on: the alternate screen, which keeps no scrollback.
  bool get altScreen => _terminal.isUsingAltBuffer;

  /// A fresh terminal of [cols] × [rows]: what came before is gone, the next bytes repaint it.
  void reset(int cols, int rows) {
    _decoder?.close();
    _decoder = null;
    _terminal = x.Terminal(maxLines: scrollback)..resize(cols, rows);
    generation++;
    if (!_disposed) notifyListeners();
  }

  /// The terminal's output: UTF-8, a character or a sequence may be cut between two writes.
  void write(List<int> bytes) {
    final terminal = _terminal;
    (_decoder ??= const Utf8Decoder(
      allowMalformed: true,
    ).startChunkedConversion(StringConversionSink.from(_Written(terminal)))).add(bytes);
  }

  /// The PTY took another size.
  void resize(int cols, int rows) {
    if (cols == this.cols && rows == this.rows) return;
    _terminal.resize(cols, rows);
  }

  /// The text of line [y] of the active buffer (from the top of the scrollback), the trailing blanks dropped.
  String lineText(int y) {
    final lines = _terminal.buffer.lines;
    if (y < 0 || y >= lines.length) return '';
    return lines[y].getText().trimRight();
  }

  /// How many lines the active buffer has (scrollback and screen).
  int get lineCount => _terminal.buffer.lines.length;

  /// The lines on screen now, top to bottom (what "Copy screen" copies).
  List<String> get screenLines {
    final top = lineCount - rows;
    return [for (var y = top < 0 ? 0 : top; y < lineCount; y++) lineText(y)];
  }

  @override
  void dispose() {
    _disposed = true;
    _decoder?.close();
    _decoder = null;
    super.dispose();
  }
}

/// Each piece of text the decoder lets go of, written into the emulator at once.
class _Written implements Sink<String> {
  _Written(this.terminal);

  final x.Terminal terminal;

  @override
  void add(String data) {
    if (data.isNotEmpty) terminal.write(data);
  }

  @override
  void close() {}
}
