import 'dart:async';
import 'dart:convert';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../backoff.dart';
import '../connect.dart';
import 'studio_snapshot.dart';

/// The Web Studio's `/ws/events`, kept open, as contract snapshots (read-only: mobile/docs/plan.md, D-l). Every message
/// that carries the Studio's state (`snapshot`, `event`, `sysop`, `theme`, `worktrees`) becomes the next [Snapshot];
/// the others are not for the app. It reconnects with [Backoff].
class StudioFeed {
  StudioFeed(this.uri, {Backoff? backoff, SocketConnector? connector, DateTime Function()? clock})
    : _backoff = backoff ?? Backoff(),
      _connect = connector ?? connectSocket,
      _clock = clock ?? (() => DateTime.now().toUtc());

  /// `ws://<studio>/ws/events`.
  final Uri uri;
  final Backoff _backoff;
  final SocketConnector _connect;
  final DateTime Function() _clock;
  final _snapshots = StreamController<Snapshot>.broadcast(sync: true);
  final _connected = StreamController<bool>.broadcast(sync: true);

  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;
  Timer? _retry;
  int _attempt = 0;
  int _counter = 0;
  bool _closed = false;
  Snapshot? _latest;

  static const _stateTypes = {'snapshot', 'event', 'sysop', 'theme', 'worktrees'};

  /// Every new state.
  Stream<Snapshot> get snapshots => _snapshots.stream;

  /// Whether the socket is open; changes as it closes and comes back.
  Stream<bool> get connected => _connected.stream;

  /// The last state, or null before the first.
  Snapshot? get latest => _latest;

  void start() {
    if (_closed) throw StateError('closed');
    _open();
  }

  Future<void> close() async {
    _closed = true;
    _retry?.cancel();
    await _subscription?.cancel();
    await _channel?.sink.close();
    await _snapshots.close();
    await _connected.close();
  }

  void _open() {
    if (_closed) return;
    final channel = _connect(uri, const {});
    _channel = channel;
    _subscription = channel.stream.listen(
      _onMessage,
      onError: (Object _) => _onClosed(channel),
      onDone: () => _onClosed(channel),
      cancelOnError: true,
    );
  }

  void _onMessage(Object? message) {
    final Map<String, Object?> json;
    try {
      json = jsonDecode(message! as String) as Map<String, Object?>;
    } on Object {
      return;
    }
    if (!_stateTypes.contains(json['type'])) return;
    final Snapshot snapshot;
    try {
      snapshot = studioSnapshot(json, counter: ++_counter, now: _clock());
    } on Object {
      return; // a shape this bridge cannot read: dropped, the next state may be fine
    }
    if (_attempt != 0 || _latest == null) _connected.add(true);
    _attempt = 0;
    _latest = snapshot;
    _snapshots.add(snapshot);
  }

  void _onClosed(WebSocketChannel channel) {
    if (channel != _channel || _closed) return;
    _channel = null;
    _connected.add(false);
    _retry = Timer(_backoff.delay(_attempt++), _open);
  }
}
