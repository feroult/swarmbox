import 'dart:async';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_link.dart';

/// A paired box through `/m/v1` (wave 3): it logs in with the device key and reads `GET /snapshot` every [poll] until
/// the events socket (plan 3.4) replaces the polling. Commands come with wave 4, signed: until then they are refused
/// (`read_only`). When the box says the device is unpaired, it stops and calls [onRevoked].
class PairedLink implements BoxLink {
  PairedLink(
    Pairing pairing, {
    BoxSession? session,
    this.poll = const Duration(seconds: 2),
    this.onRevoked,
    DateTime Function()? clock,
  }) : _session = session ?? BoxSession(pairing),
       _pairing = pairing,
       _clock = clock ?? (() => DateTime.now().toUtc()) {
    unawaited(_run());
  }

  final Pairing _pairing;
  final BoxSession _session;
  final DateTime Function() _clock;
  final Duration poll;
  final void Function()? onRevoked;
  final _changes = StreamController<Snapshot>.broadcast();
  BoxMeta? _meta;
  Snapshot? _latest;
  var _closed = false;
  Timer? _wait;
  Completer<void>? _waiting;

  @override
  LinkKind get kind => LinkKind.box;

  @override
  Snapshot? get snapshot => _latest;

  @override
  Stream<Snapshot> get changes => _changes.stream;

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

  Future<void> _run() async {
    while (!_closed) {
      try {
        _meta ??= await _session.api.meta();
        final next = await _session.snapshot();
        if (_closed) return;
        _latest = next;
        _changes.add(next);
      } on BoxApiException catch (e) {
        if (e.error.code == 'device_revoked') {
          _closed = true;
          onRevoked?.call();
          return;
        }
      } on BoxUnreachable {
        // the box is away (asleep, no network): the next turn tries again
      } on BoxProtocolError {
        // an answer the contract does not allow: the next turn tries again
      }
      await _sleep(poll);
    }
  }

  Future<void> _sleep(Duration d) {
    final done = _waiting = Completer<void>();
    _wait = Timer(d, done.complete);
    return done.future;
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
    _closed = true;
    _wait?.cancel();
    if (_waiting?.isCompleted == false) _waiting!.complete();
    _session.close();
    await _changes.close();
  }
}
