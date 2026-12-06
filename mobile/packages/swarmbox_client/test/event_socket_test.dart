import 'dart:async';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

Backoff _quick() => Backoff(base: const Duration(milliseconds: 5), max: const Duration(milliseconds: 20), jitter: 0);

/// The signals of [socket], kept, with a way to wait for one.
class _Signals {
  _Signals(EventSocket socket) {
    _sub = socket.signals.listen((s) {
      all.add(s);
      for (final w in [..._waiters]) {
        if (w.$1(s)) {
          _waiters.remove(w);
          w.$2.complete(s);
        }
      }
    });
  }

  final all = <SocketSignal>[];
  final _waiters = <(bool Function(SocketSignal), Completer<SocketSignal>)>[];
  late final StreamSubscription<SocketSignal> _sub;

  List<int> get eventNs => [
    for (final s in all)
      if (s is SocketEvent) s.event.seq.n,
  ];

  /// Waits for the next signal that [test] accepts.
  Future<SocketSignal> next(bool Function(SocketSignal) test) {
    final c = Completer<SocketSignal>();
    _waiters.add((test, c));
    return c.future.timeout(const Duration(seconds: 5));
  }

  /// Waits until the last event delivered is [n].
  Future<void> upTo(int n) async {
    if (eventNs.isNotEmpty && eventNs.last >= n) return;
    await next((s) => s is SocketEvent && s.event.seq.n >= n);
  }

  Future<void> cancel() => _sub.cancel();
}

void main() {
  late FakeBox box;
  late FakeBoxServer server;
  late EventSocket socket;
  late _Signals signals;
  late int head;

  Future<void> open({Seq? since, Duration? silence, int heartbeatS = 25, Backoff? backoff}) async {
    box = FakeBox.design();
    head = box.snapshot.headSeq.n;
    server = await FakeBoxServer.start(box, heartbeatS: heartbeatS);
    socket = EventSocket(server.base, backoff: backoff ?? _quick(), silence: silence);
    signals = _Signals(socket);
    addTearDown(() async {
      await signals.cancel();
      await socket.close();
      await server.close();
    });
    socket.start(since ?? box.snapshot.headSeq);
    await signals.next((s) => s is SocketConnected);
  }

  test('greets, then delivers the box\'s events in order', () async {
    await open();
    box
      ..setStatus('t1', AgentState.working, progress: 90)
      ..setSysop(queueLen: 2);
    await signals.upTo(head + 2);
    expect(signals.eventNs, [head + 1, head + 2]);
    expect(socket.lastSeq, Seq('e7', head + 2));
    expect(server.socketSince, ['e7:$head']);
  });

  test('from an older seq, the missed events come first', () async {
    box = FakeBox.design();
    final from = box.snapshot.headSeq;
    box
      ..setSysop(queueLen: 1)
      ..setSysop(queueLen: 2);
    server = await FakeBoxServer.start(box);
    socket = EventSocket(server.base, backoff: _quick());
    signals = _Signals(socket);
    addTearDown(() async {
      await signals.cancel();
      await socket.close();
      await server.close();
    });
    socket.start(from);
    await signals.upTo(from.n + 2);
    expect(signals.eventNs, [from.n + 1, from.n + 2]);
  });

  test('a dropped socket comes back by itself and resumes where it was, with nothing twice', () async {
    await open();
    box.setSysop(queueLen: 1);
    await signals.upTo(head + 1);
    await server.dropSockets();
    await signals.next((s) => s is SocketDown);
    box
      ..setSysop(queueLen: 2)
      ..setSysop(queueLen: 3);
    await signals.upTo(head + 3);
    expect(signals.eventNs, [head + 1, head + 2, head + 3]);
    expect(server.socketSince.last, 'e7:${head + 1}');
  });

  test('an event that comes again is not delivered twice', () async {
    await open();
    final first = box.setSysop(queueLen: 1);
    await signals.upTo(head + 1);
    server.sendFrame(first.toJson());
    box.setSysop(queueLen: 2);
    await signals.upTo(head + 2);
    expect(signals.eventNs, [head + 1, head + 2]);
    expect(server.socketSince.length, 1, reason: 'a repeat is dropped, not taken for a gap');
  });

  test('a lost frame is a gap: it reconnects at once and gets the hole', () async {
    await open();
    server.loseNext = true;
    box
      ..setSysop(queueLen: 1) // lost on the wire
      ..setSysop(queueLen: 2); // arrives first: a gap
    await signals.upTo(head + 2);
    expect(signals.eventNs, [head + 1, head + 2]);
    expect(server.socketSince, ['e7:$head', 'e7:$head']);
  });

  test('a seq the box no longer keeps is a reset, and it waits to be resumed from a snapshot', () async {
    box = FakeBox(snapshot: FakeBox.design().snapshot, meta: FakeBox.design().meta, retention: 1);
    final old = box.snapshot.headSeq;
    box
      ..setSysop(queueLen: 1)
      ..setSysop(queueLen: 2)
      ..setSysop(queueLen: 3);
    server = await FakeBoxServer.start(box);
    socket = EventSocket(server.base, backoff: _quick());
    signals = _Signals(socket);
    addTearDown(() async {
      await signals.cancel();
      await socket.close();
      await server.close();
    });
    socket.start(old);
    final reset = await signals.next((s) => s is SocketReset) as SocketReset;
    expect(reset.reason, ResetReason.tooOld);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(server.socketSince.length, 1, reason: 'no retry before resume');
    socket.resume(box.snapshot.headSeq);
    await signals.next((s) => s is SocketConnected);
    box.setSysop(queueLen: 4);
    await signals.upTo(old.n + 4);
    expect(signals.eventNs, [old.n + 4]);
  });

  test('a new epoch is a reset too', () async {
    await open();
    box.resetJournal('e8');
    box.setSysop(queueLen: 1);
    final reset = await signals.next((s) => s is SocketReset) as SocketReset;
    expect(reset.reason, ResetReason.newEpoch);
  });

  test('it answers the box\'s ping, and tells it presence and acks', () async {
    await open();
    server.sendFrame({'type': 'ping'});
    socket
      ..presence(PresenceState.background)
      ..presence(PresenceState.foreground, agentId: 't1')
      ..ack(Seq('e7', head));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(
      server.received,
      containsAll([
        {'type': 'pong'},
        {'type': 'presence', 'state': 'background'},
        {'type': 'presence', 'state': 'foreground', 'agent_id': 't1'},
        {'type': 'ack', 'seq': 'e7:$head'},
      ]),
    );
  });

  test('delivers read.synced frames as SocketReadSynced', () async {
    await open();
    final synced = signals.next((s) => s is SocketReadSynced);
    server.sendFrame({
      'type': 'read.synced',
      'seen_seq': 'e7:$head',
      'seen_agents': {'t4': '2026-11-30T13:55:00Z'},
    });
    final frame = (await synced as SocketReadSynced).synced;
    expect(frame.seenSeq, Seq('e7', head));
    expect(frame.seenAgents, {'t4': DateTime.utc(2026, 11, 30, 13, 55)});
  });

  test('delivers agent.pulse frames as SocketPulse', () async {
    await open();
    final pulse = signals.next((s) => s is SocketPulse);
    server.sendFrame({
      'type': 'agent.pulse',
      'agent_id': 't1',
      'kind': 'test',
      'label': 'pytest -q (12/14)',
      'progress': 86,
    });
    final frame = (await pulse as SocketPulse).pulse;
    expect((frame.agentId, frame.label, frame.progress), ('t1', 'pytest -q (12/14)', 86));
  });

  test('a socket silent past its limit is dead: it reconnects', () async {
    await open(silence: const Duration(milliseconds: 150));
    server.silent = true;
    await signals.next((s) => s is SocketDown);
    server.silent = false;
    await signals.next((s) => s is SocketConnected);
    expect(server.socketSince.length, 2);
  });

  test('frames and events it cannot read are dropped, not delivered', () async {
    await open();
    server
      ..sendFrame({'type': 'telepathy'})
      ..sendFrame({
        'v': 1,
        'seq': 'e7:${head + 1}',
        'type': 'agent.status',
        'data': {'agent_id': 't1'},
      });
    box.setSysop(queueLen: 1);
    await signals.upTo(head + 1);
    expect(signals.eventNs, [head + 1]);
    expect((signals.all.whereType<SocketEvent>().single.event.data as SysopStateChanged).status.queueLen, 1);
  });

  test('retryNow opens again at once, whatever the backoff says', () async {
    await open(
      backoff: Backoff(base: const Duration(seconds: 30), max: const Duration(seconds: 30), jitter: 0),
    );
    final down = signals.next((s) => s is SocketDown);
    await server.dropSockets();
    expect((await down as SocketDown).retryIn, const Duration(seconds: 30));
    final back = signals.next((s) => s is SocketConnected);
    socket.retryNow();
    await back;
    expect(socket.isOpen, isTrue);
  });

  test('a close by the box carries its code (4401: the token ended)', () async {
    await open();
    final down = signals.next((s) => s is SocketDown);
    await server.dropSockets(code: 4401, reason: 'token_expired');
    expect((await down as SocketDown).closeCode, 4401);
  });

  test('reconnect opens a new socket from the last seq, without a SocketDown', () async {
    await open();
    box.setSysop(queueLen: 1);
    await signals.upTo(head + 1);
    final back = signals.next((s) => s is SocketConnected);
    socket.reconnect();
    await back;
    expect(signals.all.whereType<SocketDown>(), isEmpty, reason: 'the link never leaves live');
    expect(server.socketSince.last, 'e7:${head + 1}');
    expect(socket.isOpen, isTrue);
  });

  test('closed, it says nothing more and opens nothing more', () async {
    await open();
    await socket.close();
    await server.dropSockets();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(server.socketSince.length, 1);
  });
}
