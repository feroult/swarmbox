import 'dart:async';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_link.dart';

/// Opens the events socket of a box (a test gives a fake one).
typedef EventSocketFactory = EventSocket Function(Uri base, HeadersProvider headers);

/// A paired box through `/m/v1`: it logs in with the device key, loads `GET /snapshot`, then follows
/// `WS /m/v1/events/ws` from its head, applying each event (`snapshot.apply`, as the fake box does). A `reset` reloads the
/// snapshot; each time the socket goes down, the snapshot is read again, which logs in again when the token ended and
/// learns that the device was unpaired (then it stops and calls [onRevoked]); a box without the socket is followed that
/// way too, at the socket's backoff. Commands come with wave 4, signed: until then they are refused (`read_only`).
class PairedLink implements BoxLink {
  PairedLink(
    Pairing pairing, {
    BoxSession? session,
    EventSocketFactory? socket,
    this.onRevoked,
    DateTime Function()? clock,
  }) : _session = session ?? BoxSession(pairing),
       _pairing = pairing,
       _clock = clock ?? (() => DateTime.now().toUtc()) {
    Map<String, String> headers() => {if (_session.token != null) 'Authorization': 'Bearer ${_session.token}'};
    _socket = (socket ?? ((base, headers) => EventSocket(base, headers: headers)))(pairing.base, headers);
    unawaited(_start());
  }

  final Pairing _pairing;
  final BoxSession _session;
  final DateTime Function() _clock;
  final void Function()? onRevoked;
  late final EventSocket _socket;
  StreamSubscription<SocketSignal>? _signals;
  final _changes = StreamController<Snapshot>.broadcast();
  BoxMeta? _meta;
  Snapshot? _latest;
  var _closed = false;
  var _started = false;
  Future<bool>? _reading;

  @override
  LinkKind get kind => LinkKind.box;

  @override
  Snapshot? get snapshot => _latest;

  @override
  Stream<Snapshot> get changes => _changes.stream;

  /// Whether the events socket is open now (the box is followed live).
  bool get live => _socket.isOpen;

  @override
  BoxMeta get meta {
    final known = _meta;
    if (known != null) return known;
    final head = _latest?.headSeq ?? const Seq('box', 0);
    return BoxMeta(
      serverTime: _clock(),
      seq: head,
      apiVersion: '1.0',
      boxVersion: '',
      boxId: _pairing.boxId,
      name: _pairing.name,
      epoch: head.epoch,
      headSeq: head,
      minAppVersion: '0.0.0',
    );
  }

  Future<void> _start() async {
    _signals = _socket.signals.listen(_onSignal);
    while (!_closed && !_started) {
      if (await _read()) {
        _started = true;
        _socket.start(_latest!.headSeq);
        return;
      }
      if (_closed) return;
      await Future<void>.delayed(const Duration(seconds: 2)); // the box is away: try again
    }
  }

  void _onSignal(SocketSignal signal) {
    if (_closed) return;
    switch (signal) {
      case SocketEvent(:final event):
        final now = _latest;
        if (now == null) return;
        try {
          _publish(now.apply(event));
        } on EpochMismatch {
          unawaited(_reload());
        }
      case SocketReset():
        unawaited(_reload());
      case SocketDown():
        unawaited(_read()); // a fresh state, a new token, or the news that the device was unpaired
      case SocketConnected():
        break;
    }
  }

  /// After a reset: the snapshot again, then the socket from its head.
  Future<void> _reload() async {
    if (await _read() && !_closed) _socket.resume(_latest!.headSeq);
  }

  /// Reads the meta (once) and the snapshot; true when it has one. One read at a time.
  Future<bool> _read() => (_reading ??= () async {
    try {
      _meta ??= await _session.api.meta();
      final next = await _session.snapshot();
      if (_closed) return false;
      _publish(next);
      return true;
    } on BoxApiException catch (e) {
      if (e.error.code == 'device_revoked') _revoked();
      return false;
    } on BoxUnreachable {
      return false; // the box is away (asleep, no network)
    } on BoxProtocolError {
      return false; // an answer the contract does not allow
    } finally {
      _reading = null;
    }
  }());

  void _publish(Snapshot next) {
    if (_closed) return;
    _latest = next;
    _changes.add(next);
  }

  void _revoked() {
    if (_closed) return;
    unawaited(close());
    onRevoked?.call();
  }

  static Never _readOnly() => throw const LinkRefusal('read_only', 'commands from the phone come with wave 4');

  @override
  Future<void> decide(String approvalId, {required bool allow}) async => _readOnly();

  @override
  Future<void> answer(String questionId, {int? option, String? text}) async => _readOnly();

  @override
  Future<Goal> sendGoal(String text, {String? targetAgentId}) async => _readOnly();

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _signals?.cancel();
    await _socket.close();
    _session.close();
    await _changes.close();
  }
}
