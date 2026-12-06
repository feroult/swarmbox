import 'dart:async';
import 'dart:convert';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

Backoff _quick() => Backoff(base: const Duration(milliseconds: 5), max: const Duration(milliseconds: 20), jitter: 0);

void main() {
  late FakeBox box;
  late FakeBoxServer server;
  late TerminalSocket socket;
  late List<TerminalSignal> got;

  Future<T> next<T extends TerminalSignal>({int after = 0}) async {
    for (final end = DateTime.now().add(const Duration(seconds: 5)); DateTime.now().isBefore(end);) {
      final hit = got.skip(after).whereType<T>().firstOrNull;
      if (hit != null) return hit;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw StateError('no $T in $got');
  }

  String output({int after = 0}) => [
    for (final s in got.skip(after))
      if (s is TerminalOutput) utf8.decode(s.bytes),
  ].join();

  Future<void> open(String agentId) async {
    box = FakeBox.design();
    server = await FakeBoxServer.start(box)
      ..terminalSize = (52, 41);
    socket = TerminalSocket(server.base, agentId, backoff: _quick());
    got = [];
    final sub = socket.signals.listen(got.add);
    addTearDown(() async {
      await sub.cancel();
      await socket.close();
      await server.close();
    });
    socket.start();
  }

  test('greets, replays the tab at the box\'s size, then follows it live', () async {
    await open('t1');
    await next<TerminalOpened>();
    final replay = await next<TerminalReplay>();
    expect((replay.cols, replay.rows, replay.altScreen), (52, 41, false));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(output(), contains('auth retry fix'));
    final before = got.length;
    box.setStatus('t1', AgentState.working, progress: 96, message: 'pytest -q tests/test_retry.py');
    await next<TerminalOutput>(after: before);
    expect(output(after: before), contains('96%'));
  });

  test('opens again after a drop, and starts from a new replay', () async {
    await open('t1');
    await next<TerminalReplay>();
    final before = got.length;
    await server.dropSockets();
    final down = await next<TerminalDown>(after: before);
    expect(down.retryIn, isNotNull);
    await next<TerminalReplay>(after: before);
    expect(server.terminalSockets, 1);
  });

  test('stops for good when the tab closes', () async {
    await open('t5');
    await next<TerminalReplay>();
    box.closeAgent('t5');
    final down = await next<TerminalDown>();
    expect((down.closeCode, down.retryIn), (terminalTabClosed, null));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(got.whereType<TerminalReplay>(), hasLength(1));
  });
}
