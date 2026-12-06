import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'backoff.dart';
import 'box_api.dart';
import 'connect.dart';

/// The box closed the terminal socket because the tab closed (1.13): it is not opened again.
const terminalTabClosed = 4404;

/// The box closed it because this device was unpaired: not opened again either.
const terminalDeviceRevoked = 4403;

/// What the terminal socket tells its owner (the full-screen terminal).
sealed class TerminalSignal {
  const TerminalSignal();
}

/// The box greeted: the socket is open (the bytes start with the device's next hold, as a [TerminalReplay]).
final class TerminalOpened extends TerminalSignal {
  const TerminalOpened();
}

/// Start a fresh terminal of [cols] × [rows]: the [TerminalOutput] that follows repaints its history and screen.
final class TerminalReplay extends TerminalSignal {
  const TerminalReplay(this.cols, this.rows, {this.altScreen = false});

  final int cols;
  final int rows;
  final bool altScreen;
}

/// The terminal's output, as its PTY painted it (a sequence may be cut between two of these).
final class TerminalOutput extends TerminalSignal {
  const TerminalOutput(this.bytes);

  final Uint8List bytes;
}

/// The PTY took another size.
final class TerminalResized extends TerminalSignal {
  const TerminalResized(this.cols, this.rows);

  final int cols;
  final int rows;
}

/// The socket closed or could not open. [retryIn] is when it tries again; null when it will not ([closeCode] 4404: the
/// tab closed; 4403: the device was unpaired).
final class TerminalDown extends TerminalSignal {
  const TerminalDown(this.cause, this.retryIn, {this.closeCode});

  final Object? cause;
  final Duration? retryIn;
  final int? closeCode;
}

/// `WS /m/v1/agents/{id}/terminal/ws` (1.13, capability `terminal.stream`): the tab's terminal, live. It reconnects with
/// [Backoff] (each new socket starts with a replay), answers the box's pings, treats a socket silent past two and a
/// half heartbeats as dead, and stops for good when the tab closes or the device is unpaired. It never sends a key.
class TerminalSocket {
  TerminalSocket(
    this.base,
    this.agentId, {
    HeadersProvider? headers,
    Backoff? backoff,
    SocketConnector? connector,
    this.silence,
  }) : _headers = headers ?? (() => const {}),
       _backoff = backoff ?? Backoff(),
       _connect = connector ?? connectSocket;

  /// The API's root, `https://<host>/m/v1`.
  final Uri base;
  final String agentId;

  /// How long a silent socket lives; null: two and a half heartbeats of the box's hello.
  final Duration? silence;

  final HeadersProvider _headers;
  final Backoff _backoff;
  final SocketConnector _connect;
  final _signals = StreamController<TerminalSignal>.broadcast(sync: true);

  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;
  Timer? _retry;
  Timer? _silenceTimer;
  Duration _silenceLimit = const Duration(seconds: 60);
  int _attempt = 0;
  bool _started = false;
  bool _opening = false;
  bool _closed = false;
  bool _over = false;

  /// What the socket says, from [start] to [close].
  Stream<TerminalSignal> get signals => _signals.stream;

  /// Whether a socket is open now.
  bool get isOpen => _channel != null;

  /// Opens the socket.
  void start() {
    if (_closed) throw StateError('closed');
    if (_started) throw StateError('started');
    _started = true;
    unawaited(_open());
  }

  /// Tries again now, without waiting for the backoff (the app came back to the foreground).
  void retryNow() {
    if (_closed || _over || !_started || _channel != null) return;
    _retry?.cancel();
    _attempt = 0;
    unawaited(_open());
  }

  Future<void> close() async {
    _closed = true;
    _retry?.cancel();
    _silenceTimer?.cancel();
    await _drop();
    await _signals.close();
  }

  Uri _uri() => base.replace(
    scheme: base.scheme == 'https' ? 'wss' : 'ws',
    path: '${base.path}/agents/${Uri.encodeComponent(agentId)}/terminal/ws',
  );

  Future<void> _open() async {
    if (_opening) return;
    _retry?.cancel();
    final Map<String, String> headers;
    _opening = true;
    try {
      headers = await _headers();
    } on Object catch (e) {
      _opening = false;
      _down(e);
      return;
    }
    _opening = false;
    if (_closed || _over || _channel != null) return;
    final channel = _connect(_uri(), headers);
    _channel = channel;
    unawaited(channel.ready.then<void>((_) {}, onError: (Object _) {}));
    _subscription = channel.stream.listen(
      (message) => _onMessage(channel, message),
      onError: (Object e) => _onClosed(channel, e),
      onDone: () => _onClosed(channel, channel.closeReason ?? channel.closeCode, channel.closeCode),
      cancelOnError: true,
    );
    _watchSilence(channel);
  }

  void _onMessage(WebSocketChannel channel, Object? message) {
    if (channel != _channel) return;
    _watchSilence(channel);
    if (message is List<int>) {
      _signals.add(TerminalOutput(message is Uint8List ? message : Uint8List.fromList(message)));
      return;
    }
    if (message is! String) return;
    final TerminalFrame frame;
    try {
      frame = TerminalFrame.fromJson(jsonDecode(message) as Map<String, Object?>);
    } on Object {
      return; // not a frame of the contract: dropped
    }
    switch (frame) {
      case TerminalHelloFrame(:final heartbeatS):
        _attempt = 0;
        _silenceLimit = silence ?? Duration(milliseconds: heartbeatS * 2500);
        _watchSilence(channel);
        _signals.add(const TerminalOpened());
      case TerminalReplayFrame(:final cols, :final rows, :final altScreen):
        _signals.add(TerminalReplay(cols, rows, altScreen: altScreen ?? false));
      case TerminalSizeFrame(:final cols, :final rows):
        _signals.add(TerminalResized(cols, rows));
      case TerminalPingFrame():
        channel.sink.add(jsonEncode(const TerminalFrame.pong().toJson()));
      case TerminalPongFrame() || UnknownTerminalFrame():
        break;
    }
  }

  void _onClosed(WebSocketChannel channel, Object? cause, [int? code]) {
    if (channel != _channel) return;
    _channel = null;
    _silenceTimer?.cancel();
    _down(cause, code);
  }

  void _down(Object? cause, [int? code]) {
    if (_closed || _over) return;
    if (code == terminalTabClosed || code == terminalDeviceRevoked) {
      _over = true;
      _signals.add(TerminalDown(cause, null, closeCode: code));
      return;
    }
    final wait = _backoff.delay(_attempt++);
    _signals.add(TerminalDown(cause, wait, closeCode: code));
    _retry = Timer(wait, () => unawaited(_open()));
  }

  void _watchSilence(WebSocketChannel channel) {
    _silenceTimer?.cancel();
    _silenceTimer = Timer(_silenceLimit, () {
      if (channel == _channel) unawaited(channel.sink.close());
    });
  }

  Future<void> _drop() async {
    final channel = _channel;
    _channel = null;
    _silenceTimer?.cancel();
    await _subscription?.cancel();
    _subscription = null;
    if (channel != null) await channel.sink.close();
  }
}
