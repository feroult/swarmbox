import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../domain/lens.dart';

/// How often the Lens reads the screen while it is seen (sysop-first-design §3.9).
const lensScreenEvery = Duration(seconds: 2);

/// How often the full-screen terminal reads it: typing in it wants its echo soon.
const terminalScreenEvery = Duration(seconds: 1);

/// How many lines of the screen the Lens asks for (the box gives 200 at most).
const lensScreenLines = 120;

/// A tab's screen, read every [lensScreenEvery] with `?since=` (a `304` changes nothing) while one of its watchers is on
/// ([ScreenPoller.watch]): each view of it (the Lens's preview, the full-screen terminal) turns its own watch on while it
/// is the screen in front and the app is in the foreground, and off otherwise; one view going away never stops another's.
final screenProvider = NotifierProvider.autoDispose.family<ScreenPoller, ScreenText, String>(ScreenPoller.new);

class ScreenPoller extends Notifier<ScreenText> {
  ScreenPoller(this.agentId);

  final String agentId;
  Timer? _timer;
  Timer? _echo;
  Duration? _every;
  String? _sig;
  bool _reading = false;
  bool _again = false;

  /// The views that watch it now, and whether each wants the terminal's pace.
  final _watchers = <Object, bool>{};

  /// Whether it reads now.
  bool get watching => _timer != null;

  @override
  ScreenText build() {
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
      _echo?.cancel();
    });
    return const ScreenText();
  }

  /// [who] watches it ([on]: reads now and then every [lensScreenEvery], or [terminalScreenEvery] when [fast]), or
  /// stops watching; it reads while anyone watches.
  void watch(Object who, {required bool on, bool fast = false}) {
    if (on) {
      _watchers[who] = fast;
    } else {
      _watchers.remove(who);
    }
    final every = _watchers.isEmpty ? null : (_watchers.values.any((f) => f) ? terminalScreenEvery : lensScreenEvery);
    if (every == _every) return;
    final was = _every;
    _every = every;
    _timer?.cancel();
    _timer = every == null ? null : Timer.periodic(every, (_) => unawaited(_read()));
    if (every == null) _echo?.cancel();
    if (was == null && every != null) unawaited(_read());
  }

  /// Reads now, and once more a moment later: after a key was typed, its echo.
  void poke() {
    if (!watching) return;
    unawaited(_read());
    _echo?.cancel();
    _echo = Timer(const Duration(milliseconds: 400), () {
      if (ref.mounted && watching) unawaited(_read());
    });
  }

  Future<void> _read() async {
    final link = ref.read(boxLinkProvider);
    if (link == null) return;
    if (_reading) {
      _again = true; // asked while a read is out: once more after it
      return;
    }
    _reading = true;
    try {
      final screen = await link.screen(agentId, lines: lensScreenLines, since: _sig);
      if (!ref.mounted) return;
      if (screen == null) {
        if (state.failed) {
          state = ScreenText(
            lines: state.lines,
            styles: state.styles,
            loaded: state.loaded,
            altScreen: state.altScreen,
          );
        }
        return;
      }
      _sig = screen.sig;
      state = screenText(screen);
    } on LinkRefusal {
      if (ref.mounted) {
        state = ScreenText(
          lines: state.lines,
          styles: state.styles,
          loaded: state.loaded,
          failed: true,
          altScreen: state.altScreen,
        );
      }
    } finally {
      _reading = false;
      if (_again && ref.mounted) {
        _again = false;
        unawaited(_read());
      }
    }
  }
}

/// The box's screen as the app shows it: its colours when it gave them (1.5), else its marks read.
ScreenText screenText(wire.AgentScreen s) {
  final styles = s.styles;
  if (styles == null) {
    final read = [for (final l in s.lines) markedLine(l)];
    return ScreenText(
      lines: [for (final r in read) r.$1],
      styles: [for (final r in read) r.$2],
      loaded: true,
      altScreen: s.altScreen,
    );
  }
  TermColor? color(Object? c) => switch (c) {
    final int i when i >= 0 && i <= 255 => TermColor.index(i),
    final String h when RegExp(r'^#[0-9a-f]{6}$').hasMatch(h) => TermColor.rgb(int.parse(h.substring(1), radix: 16)),
    _ => null,
  };
  return ScreenText(
    lines: s.lines,
    styles: [
      for (var i = 0; i < s.lines.length; i++)
        [
          if (i < styles.length)
            for (final r in styles[i])
              TermRun(
                at: r.at,
                len: r.len,
                fg: color(r.fg),
                bg: color(r.bg),
                bold: r.bold ?? false,
                dim: r.dim ?? false,
                italic: r.italic ?? false,
                underline: r.underline ?? false,
                inverse: r.inverse ?? false,
              ),
        ],
    ],
    loaded: true,
    altScreen: s.altScreen,
  );
}
