import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_client/swarmbox_client.dart'
    show
        TerminalDown,
        TerminalOpened,
        TerminalOutput,
        TerminalReplay,
        TerminalResized,
        TerminalSignal,
        terminalTabClosed;
import 'package:swarmbox_terminal/swarmbox_terminal.dart';

import '../../../core/connection/box_link.dart';

/// Where a tab's live terminal is (m-v1 1.13): what the full-screen terminal shows, the stream or the polled screen.
enum LiveTerminalPhase {
  /// The box cannot stream (no `terminal.stream`, a Studio bridge): the polled screen, for good.
  unsupported,

  /// Nobody watches, or the socket is opening, or waits for the first replay: the polled screen meanwhile.
  waiting,

  /// The stream is on: [LiveTerminal.buffer] is the terminal.
  live,

  /// The socket is down and tries again: the polled screen meanwhile.
  down,

  /// The tab closed (or the device was unpaired): the stream will not come back.
  ended,
}

/// A tab's terminal, live, while the full-screen terminal watches it ([LiveTerminal.watch]): the box's stream written
/// into [LiveTerminal.buffer], reset at each replay, resized with the PTY. Nothing is cached: leaving closes the socket.
final liveTerminalProvider = NotifierProvider.autoDispose.family<LiveTerminal, LiveTerminalPhase, String>(
  LiveTerminal.new,
);

class LiveTerminal extends Notifier<LiveTerminalPhase> {
  LiveTerminal(this.agentId);

  final String agentId;

  /// The emulator the stream is written into; the surface draws it.
  final buffer = TerminalBuffer();

  StreamSubscription<TerminalSignal>? _signals;
  final _watchers = <Object>{};

  @override
  LiveTerminalPhase build() {
    ref.onDispose(() {
      unawaited(_signals?.cancel());
      _signals = null;
      buffer.dispose();
    });
    // A new link (another box, the demo): start over on it.
    ref.listen(boxLinkProvider, (_, _) {
      _stop();
      if (_watchers.isNotEmpty) _start();
    });
    return ref.read(boxLinkProvider)?.capabilities.contains('terminal.stream') ?? false
        ? LiveTerminalPhase.waiting
        : LiveTerminalPhase.unsupported;
  }

  /// [who] (a view of the terminal) watches it now ([on]) or no longer; the socket is open while anyone does. Views
  /// call it from their life-cycle, so the socket opens or closes just after (a provider never changes mid-build).
  void watch(Object who, {required bool on}) {
    if (on) {
      _watchers.add(who);
    } else {
      _watchers.remove(who);
    }
    if (_syncing) return;
    _syncing = true;
    scheduleMicrotask(() {
      _syncing = false;
      if (!ref.mounted) return;
      // again too while watched: the box's capabilities may be known by now
      if (_watchers.isNotEmpty && _signals == null) _start();
      if (_watchers.isEmpty && _signals != null) _stop();
    });
  }

  bool _syncing = false;

  void _start() {
    if (_signals != null || state == LiveTerminalPhase.ended) return;
    final stream = ref.read(boxLinkProvider)?.terminal(agentId);
    if (stream == null) {
      state = LiveTerminalPhase.unsupported;
      return;
    }
    state = LiveTerminalPhase.waiting;
    _signals = stream.listen(_on, onDone: () => _signals = null);
  }

  void _stop() {
    unawaited(_signals?.cancel());
    _signals = null;
    if (state == LiveTerminalPhase.live || state == LiveTerminalPhase.down) state = LiveTerminalPhase.waiting;
  }

  void _on(TerminalSignal s) {
    if (!ref.mounted) return;
    switch (s) {
      case TerminalOpened():
        if (state == LiveTerminalPhase.down) state = LiveTerminalPhase.waiting;
      case TerminalReplay(:final cols, :final rows):
        buffer.reset(cols, rows);
        state = LiveTerminalPhase.live;
      case TerminalOutput(:final bytes):
        if (state == LiveTerminalPhase.live) buffer.write(bytes);
      case TerminalResized(:final cols, :final rows):
        if (state == LiveTerminalPhase.live) buffer.resize(cols, rows);
      case TerminalDown(:final retryIn, :final closeCode):
        state = retryIn == null
            ? (closeCode == terminalTabClosed ? LiveTerminalPhase.ended : LiveTerminalPhase.unsupported)
            : LiveTerminalPhase.down;
    }
  }
}
