import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox/features/sysop/application/unread_provider.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

void main() {
  group('Wave 4 presence & ack emission', () {
    testWidgets('app lifecycle sends foreground/background presence and Lens sends agent_id', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);

      void pauseApp() {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      }

      void resumeApp() {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }

      // Pause -> background (no agentId)
      pauseApp();
      await tester.pump();
      expect(link.presences.last, (PresenceState.background, null));

      // Resume on Home -> foreground (no agentId)
      resumeApp();
      await tester.pump();
      expect(link.presences.last, (PresenceState.foreground, null));

      // Open Lens for t2 -> foreground with agentId: 't2'
      await tester.tap(find.byKey(const Key('home-agent-t2')));
      await tester.pumpAndSettle();
      expect(link.presences.last, (PresenceState.foreground, 't2'));

      // Pause & resume while in Lens -> restores agentId: 't2'
      pauseApp();
      await tester.pump();
      expect(link.presences.last, (PresenceState.background, null));
      resumeApp();
      await tester.pump();
      expect(link.presences.last, (PresenceState.foreground, 't2'));

      // Back to Home -> foreground with null agentId
      await tester.tap(find.byKey(const Key('back')));
      await tester.pumpAndSettle();
      expect(link.presences.last, (PresenceState.foreground, null));
    });

    testWidgets('opening an agent or Sysop catch-up emits ack(headSeq)', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);

      expect(link.acks, isEmpty);
      await tester.tap(find.byKey(const Key('home-agent-t1')));
      await tester.pumpAndSettle();
      expect(link.acks, [link.box.snapshot.headSeq]);
    });
  });

  group('Wave 4 read.synced & snapshot seen_agents', () {
    testWidgets('read.synced frame immediately clears unread badge and dot on Mobile', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);

      // Design box starts with unread summaries -> unread-badge is visible on _SysopPinnedCard.
      expect(find.byKey(const Key('unread-badge')), findsOneWidget);

      // Simulate Web Studio reading all tabs with summaries at designMoment.
      final seenAgents = {
        for (final a in link.box.snapshot.agents)
          if (a.summary != null) a.agentId: designMoment.add(const Duration(seconds: 1)),
      };
      link.emitReadSynced(ReadSyncedFrame(seenSeq: link.box.snapshot.headSeq, seenAgents: seenAgents));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('unread-badge')), findsNothing);
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      expect(container.read(unreadAgentIdsProvider), isEmpty);
      expect(container.read(seenSummariesProvider.notifier).seenSeq, link.box.snapshot.headSeq);
    });

    test('snapshot seen_agents and seen_seq hydrate SeenSummaries without unread badge', () async {
      final box = FakeBox.design(clock: () => designMoment);
      final seenAgents = {
        for (final a in box.snapshot.agents)
          if (a.summary != null) a.agentId: designMoment.add(const Duration(seconds: 1)),
      };
      final snapWithSeen = box.snapshot.copyWith(seenSeq: box.snapshot.headSeq, seenAgents: seenAgents);
      final link = TestLink();
      addTearDown(link.close);
      final container = ProviderContainer(
        overrides: [
          boxLinkProvider.overrideWithValue(link),
          boxSnapshotProvider.overrideWithValue(AsyncData(snapWithSeen)),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(unreadAgentIdsProvider), isEmpty);
      expect(container.read(seenSummariesProvider.notifier).seenSeq, box.snapshot.headSeq);
    });
  });

  group('Wave 4 sysop.notify consumption', () {
    testWidgets('sysop.notify shows subtle SnackBar on Home and renders as conversation note', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);

      link.emitNotify(
        const SysopNotify(
          text: '3 agents finished while you were away',
          level: NotifyLevel.ok,
          severity: AttentionSeverity.p2,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('sysop-notify-snackbar')), findsOneWidget);
      expect(find.text('3 agents finished while you were away'), findsOneWidget);

      // Open SysopChat: notice is also recorded subtly in the conversation.
      await tester.tap(find.byKey(const Key('sysop-pinned-card')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('conversation')),
          matching: find.text('3 agents finished while you were away'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Wave 4 briefing integration', () {
    testWidgets('getBriefing enriches _SysopPinnedCard when sysop.sentence is empty and capability is present', (
      tester,
    ) async {
      final baseBox = FakeBox.design(clock: () => designMoment);
      final noSentenceSnap = baseBox.snapshot.copyWith(sysop: baseBox.snapshot.sysop!.copyWith(sentence: ''));
      final box = FakeBox(meta: baseBox.meta, snapshot: noSentenceSnap, clock: () => designMoment);
      final link = TestLink(box: box)
        ..briefingOverride = Briefing(
          serverTime: designMoment,
          seq: const Seq('e1', 50),
          headline: '2 ready for review, 1 worktree clean to merge',
          completed: [
            BriefingItem(
              kind: BriefingItemKind.done,
              id: 't1',
              title: 'Auth Retry Fix',
              agentId: 't1',
              at: designMoment,
            ),
          ],
        );
      await pumpDemoApp(tester, link: link);
      await tester.pumpAndSettle();

      expect(link.briefingCalls, greaterThanOrEqualTo(1));
      expect(find.text('2 ready for review, 1 worktree clean to merge'), findsOneWidget);

      // Clear unread summaries via read.synced, then open SysopChat -> briefing enriches empty catch-up.
      final seenAgents = {
        for (final a in link.box.snapshot.agents)
          if (a.summary != null) a.agentId: designMoment.add(const Duration(seconds: 1)),
      };
      link.emitReadSynced(ReadSyncedFrame(seenSeq: link.box.snapshot.headSeq, seenAgents: seenAgents));
      await tester.pumpAndSettle();

      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sysopChat);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('briefing-catch-up')), findsOneWidget);
      expect(find.byKey(const Key('briefing-headline')), findsOneWidget);
    });

    testWidgets('getBriefing is skipped when capability briefing is absent', (tester) async {
      final link = TestLink(only: const {'sysop', 'summaries'});
      await pumpDemoApp(tester, link: link);

      expect(link.briefingCalls, 0);
    });
  });

  group('Wave 4 PairedLink wire integration', () {
    late FakeBoxServer server;
    late Pairing pairing;

    setUpAll(() {
      final mocked = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = mocked);
    });

    setUp(() async {
      server = await FakeBoxServer.start(FakeBox.design())
        ..auth = true
        ..codes.add('AAAAAAAAAAAAAAAAAAAAAA');
      addTearDown(server.close);
      pairing = await pairDevice(server.base, code: 'AAAAAAAAAAAAAAAAAAAAAA', deviceName: 'Phone', platform: 'android');
    });

    test('PairedLink sends presence & ack frames, handles read.synced, and fetches briefing', () async {
      late _SpyEventSocket spy;
      final link = PairedLink(
        pairing,
        socket: (base, headers) => spy = _SpyEventSocket(base, headers: headers),
        firstRetry: const Duration(milliseconds: 50),
      );
      addTearDown(link.close);

      // Wait for snapshot to load and socket to start.
      await link.changes.first.timeout(const Duration(seconds: 5));
      await spy.started.future.timeout(const Duration(seconds: 5));

      final liveFuture = link.statusChanges
          .firstWhere((s) => s.health == LinkHealth.live)
          .timeout(const Duration(seconds: 5));
      spy.emit(
        SocketConnected(
          HelloFrame(
            headSeq: link.snapshot!.headSeq,
            epoch: link.snapshot!.epoch,
            serverTime: link.snapshot!.serverTime,
            heartbeatS: 20,
          ),
        ),
      );
      await liveFuture;

      // On connect, initial foreground presence is emitted.
      expect(spy.presences, [(PresenceState.foreground, null)]);

      // sendPresence with agentId + ack
      link.sendPresence(PresenceState.foreground, agentId: 't2');
      link.ack(link.snapshot!.headSeq);
      expect(spy.presences.last, (PresenceState.foreground, 't2'));
      expect(spy.acks, [link.snapshot!.headSeq]);

      // Incoming read.synced frame surfaces on link.readSynced
      final readSyncedFuture = link.readSynced.first.timeout(const Duration(seconds: 5));
      spy.emit(
        SocketReadSynced(
          ReadSyncedFrame(seenSeq: link.snapshot!.headSeq, seenAgents: {'t1': DateTime.utc(2026, 12, 1, 20)}),
        ),
      );
      final synced = await readSyncedFuture;
      expect(synced.seenSeq, link.snapshot!.headSeq);
      expect(synced.seenAgents['t1'], DateTime.utc(2026, 12, 1, 20));

      // getBriefing calls GET /m/v1/briefing
      final briefing = await link.getBriefing(since: link.snapshot!.headSeq);
      expect(briefing, isNotNull);
      expect(briefing!.headline, isNotEmpty);
    });
  });
}

class _SpyEventSocket extends EventSocket {
  _SpyEventSocket(super.base, {super.headers});

  final _controller = StreamController<SocketSignal>.broadcast(sync: true);
  final started = Completer<void>();
  final List<(PresenceState, String?)> presences = [];
  final List<Seq> acks = [];
  bool _open = false;

  @override
  Stream<SocketSignal> get signals => _controller.stream;

  @override
  bool get isOpen => _open;

  @override
  void start([Seq? since]) {
    _open = true;
    if (!started.isCompleted) started.complete();
  }

  void emit(SocketSignal signal) => _controller.add(signal);

  @override
  void presence(PresenceState state, {String? agentId}) => presences.add((state, agentId));

  @override
  void ack(Seq seq) => acks.add(seq);

  @override
  Future<void> close() async {
    _open = false;
    await _controller.close();
  }
}
