import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/box_clock.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/agents/domain/agent_card.dart';
import 'package:swarmbox/features/sysop/application/sysop_home_provider.dart';
import 'package:swarmbox/features/sysop/domain/sysop_home.dart';
import 'package:swarmbox/features/sysop/domain/turn.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

/// The design's moment.
final _now = DateTime.utc(2026, 11, 30, 9, 43, 54);

/// The app's providers over the design's box, at its moment.
Future<(ProviderContainer, DemoLink)> _start() async {
  final link = DemoLink(box: FakeBox.design(clock: () => _now));
  final container = ProviderContainer(
    overrides: [boxLinkProvider.overrideWithValue(link), phoneClockProvider.overrideWithValue(() => _now)],
  );
  addTearDown(() {
    container.dispose();
    link.close();
  });
  container.listen(boxSnapshotProvider, (_, _) {});
  container.listen(tickProvider, (_, _) {});
  await container.read(boxSnapshotProvider.future);
  await container.read(tickProvider.future);
  return (container, link);
}

SysopHome _home(ProviderContainer c) => c.read(sysopHomeProvider)!;

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('the box, its agents on the rail (no shells, in tab order) and how many are busy', () async {
    final (c, _) = await _start();
    final home = _home(c);
    expect(home.boxName, 'devbox');
    // by folder (shop-api, then swarmbox), then by tab: the design's rail
    expect(home.agents.map((a) => a.title), ['Auth Retry Fix', 'Backoff Cap', 'Rate Limits', 'App Flutter UX']);
    expect(home.busy, 2);
    expect((home.allowPending, home.needsYou, home.goalLive, home.hasSysop), (true, true, true, true));
  });

  test('the conversation: your words, where they came from, the sysop\'s steps and the held action', () async {
    final (c, _) = await _start();
    final turn = _home(c).turns.single;
    expect(turn.text, 'Fix the failing auth test and get the build green');
    expect((turn.origin, turn.target?.title), (GoalOrigin.voice, 'Auth Retry Fix'));
    expect(turn.steps.map((s) => s.mark), [StepMark.done, StepMark.done, StepMark.done, StepMark.live]);
    final held = turn.held!;
    expect(
      (held.agentTitle, held.risk, held.countdown, held.text),
      ('shop-api', Risk.high, false, 'sudo apt-get install -y libpq-dev'),
    );
    expect(held.reasons, ['sudo', 'system package']);
  });

  test('the live goal\'s target is pointed at until you choose; a tap points elsewhere, a tap again clears', () async {
    final (c, link) = await _start();
    final point = c.read(pointedAgentProvider.notifier);
    expect(_home(c).pointed?.title, 'Auth Retry Fix');
    point.toggle('t2', current: _home(c).pointed?.agentId);
    expect(_home(c).pointed?.title, 'Backoff Cap');
    point.toggle('t2', current: _home(c).pointed?.agentId);
    expect(_home(c).pointed, isNull);
    point.toggle('t3', current: _home(c).pointed?.agentId);
    link.box.closeTab('t3');
    await _settle();
    expect(_home(c).pointed, isNull, reason: 'a closed tab is no longer pointed at');
  });

  test('the held action has its 47 seconds, in the box\'s time', () async {
    final (c, _) = await _start();
    final deadline = _home(c).turns.single.held!.deadline;
    expect(c.read(timeLeftProvider(deadline)), const Duration(seconds: 47));
    expect(c.read(timeLeftProvider(null)), isNull);
    expect(c.read(timeLeftProvider(_now.subtract(const Duration(minutes: 1)))), Duration.zero);
  });

  test('Allow resolves it: the turn holds nothing more and nothing waits for Allow', () async {
    final (c, _) = await _start();
    await c.read(sysopCommandsProvider).decide('ap_9', allow: true);
    await _settle();
    expect(_home(c).turns.single.held, isNull);
    expect(_home(c).allowPending, isFalse);
  });

  test('the box\'s agents follow its events: a tab that starts working counts as busy', () async {
    final (c, link) = await _start();
    link.box.setStatus('t4', wire.AgentState.working, message: 'writing');
    await _settle();
    expect(_home(c).busy, 3);
    expect(_home(c).agents.singleWhere((a) => a.title == 'Rate Limits').status, AgentStatus.working);
  });

  test('without a box there is no home', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(sysopHomeProvider), isNull);
  });

  test('a refusal of the box becomes a failure the screen can say', () async {
    final (c, _) = await _start();
    await c.read(sysopCommandsProvider).decide('ap_9', allow: true);
    await expectLater(
      c.read(sysopCommandsProvider).decide('ap_9', allow: true),
      throwsA(isA<CommandFailure>().having((f) => f.kind, 'kind', CommandFailureKind.gone)),
    );
  });
}
