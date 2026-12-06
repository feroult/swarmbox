import 'dart:async';
import 'dart:convert';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'backoff.dart';
import 'box_api.dart';
import 'connect.dart';

/// What the events socket tells its owner (the app's connection layer).
sealed class SocketSignal {
  const SocketSignal();
}

/// The box greeted: the link is live, at [hello]'s head.
final class SocketConnected extends SocketSignal {
  const SocketConnected(this.hello);

  final HelloFrame hello;
}

/// The next event, in seq order: no gap, no repeat.
final class SocketEvent extends SocketSignal {
  const SocketEvent(this.event);

  final BoxEvent event;
}

/// The box cannot resume from where the app was: load the snapshot, then [EventSocket.resume] from its head. The
/// socket waits until then.
final class SocketReset extends SocketSignal {
  const SocketReset(this.reason);

  final ResetReason reason;
}

/// The socket closed or could not open; the next try is in [retryIn]. [closeCode] is the box's when it closed it
/// (4401: the token ended, log in before the next try; 4403: unpaired).
final class SocketDown extends SocketSignal {
  const SocketDown(this.cause, this.retryIn, {this.closeCode});

  final Object? cause;
  final Duration retryIn;
  final int? closeCode;
}

/// Cross-device read state synced from Web Studio or another device (1.6).
final class SocketReadSynced extends SocketSignal {
  const SocketReadSynced(this.synced);

  final ReadSyncedFrame synced;
}

/// A live agent activity pulse (1.6): never journalled, no seq, so it is delivered as it comes and never resent.
final class SocketPulse extends SocketSignal {
  const SocketPulse(this.pulse);

  final AgentPulseFrame pulse;
}

/// `WS /m/v1/events/ws` (04 §4.3), kept open: it reconnects with [Backoff], resumes from the last seq it delivered
/// (the box resends what was missed), drops a repeated event, reconnects at once on a gap (a lost frame), answers the
/// box's pings, and treats a socket that stays silent past its heartbeat as dead.
class EventSocket {
  EventSocket(this.base, {HeadersProvider? headers, Backoff? backoff, SocketConnector? connector, this.silence})
    : _headers = headers ?? (() => const {}),
      _backoff = backoff ?? Backoff(),
      _connect = connector ?? connectSocket;

  /// The API's root, `https://<host>/m/v1`.
  final Uri base;

  /// How long a silent socket lives; null: two and a half heartbeats of the box's hello.
  final Duration? silence;

  final HeadersProvider _headers;
  final Backoff _backoff;
  final SocketConnector _connect;
  final _signals = StreamController<SocketSignal>.broadcast(sync: true);

  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;
  Timer? _retry;
  Timer? _silenceTimer;
  Duration _silenceLimit = const Duration(seconds: 60);
  Seq? _last;
  int _attempt = 0;
  bool _started = false;
  bool _waitingResume = false;
  bool _reopening = false;
  bool _opening = false;
  bool _closed = false;

  /// What the socket says, from [start] to [close].
  Stream<SocketSignal> get signals => _signals.stream;

  /// The seq of the last event delivered.
  Seq? get lastSeq => _last;

  /// Whether a socket is open now.
  bool get isOpen => _channel != null;

  /// After a [SocketReset], until [resume]: the socket waits for its owner's snapshot.
  bool get waitingResume => _waitingResume;

  /// Opens the socket: from [since] (the snapshot's head), or from now.
  void start([Seq? since]) {
    if (_closed) throw StateError('closed');
    if (_started) throw StateError('started');
    _started = true;
    _last = since;
    _open();
  }

  /// After a [SocketReset]: go on from [since], the head of the snapshot just loaded.
  void resume(Seq since) {
    if (_closed || !_waitingResume) return;
    _waitingResume = false;
    _last = since;
    _attempt = 0;
    _open();
  }

  /// Tries again now, without waiting for the backoff (the app came back to the foreground, the network changed).
  void retryNow() {
    if (_closed || _waitingResume || _reopening || !_started || _channel != null) return;
    _retry?.cancel();
    _attempt = 0;
    _open();
  }

  /// Opens a new socket from the last seq at once, the open one closed without a [SocketDown] (a renewed token: the
  /// link stays live). Nothing when none is open: the next try reads the headers anew anyway.
  void reconnect() {
    if (_closed || _waitingResume || _reopening || _channel == null) return;
    unawaited(_reopen());
  }

  /// Tells the box whether the app is looking (the push dispatcher skips a device that is), and optionally which tab
  /// is currently in view.
  void presence(PresenceState state, {String? agentId}) => _send(ControlFrame.presence(state: state, agentId: agentId));

  /// Tells the box what this device has seen.
  void ack(Seq seq) => _send(ControlFrame.ack(seq: seq));

  Future<void> close() async {
    _closed = true;
    _retry?.cancel();
    _silenceTimer?.cancel();
    await _drop();
    await _signals.close();
  }

  Uri _uri() {
    final ws = base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '${base.path}/events/ws',
      queryParameters: _last == null ? null : {'since': _last.toString()},
    );
    return ws;
  }

  Future<void> _open() async {
    // One open at a time: the headers may take a login, and a retry or a wake may come meanwhile.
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
    if (_closed || _waitingResume || _channel != null) return;
    final channel = _connect(_uri(), headers);
    _channel = channel;
    // A refused upgrade (a 401 of Access, a box that is down) fails `ready` too: the stream's onError reports it, so this
    // one is only kept from escaping as an unhandled error.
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
    final Map<String, Object?> json;
    try {
      json = jsonDecode(message! as String) as Map<String, Object?>;
    } on Object {
      return; // not a message of the contract: dropped
    }
    if (ControlFrame.isFrame(json)) {
      _onFrame(channel, json);
      return;
    }
    final BoxEvent event;
    try {
      event = BoxEvent.fromJson(json);
    } on Object {
      return; // a known type that breaks its schema: the box's bug; dropped rather than applied half
    }
    final last = _last;
    if (last != null && event.seq.epoch != last.epoch) {
      _reset(ResetReason.newEpoch);
      return;
    }
    if (last != null && event.seq.n <= last.n) return; // already delivered
    if (last != null && !last.isFollowedBy(event.seq)) {
      // A lost frame: reconnect from the last one delivered, and the box sends the hole again.
      unawaited(_reopen());
      return;
    }
    _last = event.seq;
    _signals.add(SocketEvent(event));
  }

  void _onFrame(WebSocketChannel channel, Map<String, Object?> json) {
    final ControlFrame frame;
    try {
      frame = ControlFrame.fromJson(json);
    } on Object {
      return;
    }
    switch (frame) {
      case HelloFrame():
        _attempt = 0;
        _silenceLimit = silence ?? Duration(milliseconds: frame.heartbeatS * 2500);
        _watchSilence(channel);
        _last ??= frame.headSeq;
        _signals.add(SocketConnected(frame));
      case ResetFrame(:final reason):
        _reset(reason);
      case PingFrame():
        _send(const ControlFrame.pong());
      case ReadSyncedFrame():
        _signals.add(SocketReadSynced(frame));
      case AgentPulseFrame():
        _signals.add(SocketPulse(frame));
      case PongFrame() || PresenceFrame() || AckFrame() || UnknownFrame():
        break;
    }
  }

  void _reset(ResetReason reason) {
    _waitingResume = true;
    unawaited(_drop());
    _signals.add(SocketReset(reason));
  }

  void _onClosed(WebSocketChannel channel, Object? cause, [int? code]) {
    if (channel != _channel) return;
    _channel = null;
    _silenceTimer?.cancel();
    _down(cause, code);
  }

  void _down(Object? cause, [int? code]) {
    if (_closed || _waitingResume) return;
    final wait = _backoff.delay(_attempt++);
    _signals.add(SocketDown(cause, wait, closeCode: code));
    _retry = Timer(wait, _open);
  }

  /// Closes the open socket and opens another from the last seq, one at a time.
  Future<void> _reopen() async {
    _reopening = true;
    try {
      await _drop();
    } finally {
      _reopening = false;
    }
    if (!_closed && !_waitingResume && _channel == null) await _open();
  }

  void _watchSilence(WebSocketChannel channel) {
    _silenceTimer?.cancel();
    _silenceTimer = Timer(_silenceLimit, () {
      if (channel == _channel) unawaited(channel.sink.close());
    });
  }

  void _send(ControlFrame frame) {
    final channel = _channel;
    if (channel != null) channel.sink.add(jsonEncode(frame.toJson()));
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
