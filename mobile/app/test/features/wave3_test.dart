import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/agent_detail/application/summary_log.dart';
import 'package:swarmbox/features/sysop/application/sysop_home_provider.dart';
import 'package:swarmbox/features/sysop/application/unread_provider.dart';
import 'package:swarmbox/features/voice/application/speak_controller.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';
import '../support/links.dart';

/// Offline link that has no live snapshot yet (simulates reopening the app offline).
class _OfflineBoxLink implements BoxLink {
  _OfflineBoxLink(this.meta);

  @override
  final BoxMeta meta;

  @override
  bool get metaKnown => true;

  final _changes = StreamController<Snapshot>.broadcast();

  @override
  LinkKind get kind => LinkKind.box;

  @override
  Snapshot? get snapshot => null;

  @override
  Stream<Snapshot> get changes => _changes.stream;

  @override
  LinkStatus get status => LinkStatus(LinkHealth.degraded, since: designMoment, lastLive: designMoment);

  @override
  Stream<LinkStatus> get statusChanges => const Stream.empty();

  @override
  Set<String> get capabilities => meta.capabilities;

  @override
  void wake() {}

  @override
  Future<void> retry() async {}

  static Never _offline() => throw const LinkRefusal('unreachable', 'offline');

  @override
  Future<void> decide(String approvalId, {required bool allow, bool stepUp = false}) async => _offline();

  @override
  Future<void> answer(String questionId, String text) async => _offline();

  @override
  Future<String?> sendGoal(String text, {String? agentHint}) async => _offline();

  @override
  Future<void> stop() async => _offline();

  @override
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false}) async =>
      _offline();

  @override
  Future<void> requestSummary(String agentId) async => _offline();

  @override
  Future<void> holdSize(String agentId, int cols, int rows) async {}

  @override
  Future<void> releaseSize(String agentId) async {}

  @override
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) async => _offline();

  @override
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint}) async => _offline();

  @override
  Future<CreateAgentResult> createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
    NewFolderRequest? newFolder,
  }) async => _offline();

  @override
  Future<void> closeAgent(String agentId, {bool? dropPin, bool? park}) async => _offline();

  @override
  Future<void> renameAgent(String agentId, String title) async => _offline();

  @override
  Future<void> interruptAgent(String agentId) async => _offline();

  @override
  Future<void> respondDialog(String agentId, String optionId, {required String dialogId, bool stepUp = false}) async =>
      _offline();

  @override
  Future<WakeParkedResult> wakeParked(String pinId, {String? worktreeChoice}) async => _offline();

  @override
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) async => _offline();

  @override
  Future<void> resetSysop() async => _offline();

  @override
  Future<void> updateSysopConfig(Autonomy autonomy) async => _offline();

  @override
  Future<VoiceTranscriptResult> transcribeVoice(Uint8List wav, {String? agentHint}) async => _offline();

  @override
  void sendPresence(PresenceState state, {String? agentId}) {}

  @override
  void ack(Seq seq) {}

  @override
  Stream<ReadSyncedFrame> get readSynced => const Stream.empty();

  @override
  Stream<SysopNotification> get notifications => const Stream.empty();

  @override
  Stream<BoxTheme> get boxThemes => const Stream.empty();

  @override
  Stream<AgentPulseFrame> get pulses => const Stream.empty();

  @override
  Future<Briefing?> getBriefing({Seq? since}) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> close() async => _changes.close();
}

Future<void> _untilRecording(WidgetTester tester, FakeMicrophone mic) async {
  for (var i = 0; i < 10 && !mic.recording; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pump();
  expect(mic.recording, isTrue);
}

/// Home's Merge opens the worktree's merge sheet (M71): Merge there, and confirm Close & remove.
Future<void> _mergeFromSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('wt-merge-go')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('wt-merge-confirm-ok')));
  await tester.pumpAndSettle();
}

void main() {
  group('Wave 3 deterministic actions (0 LLM)', () {
    testWidgets('+ NewSessionSheet calls createAgent and does NOT call sendGoal', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);

      await tester.tap(find.byKey(const Key('to-new-session')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new-session-submit')));
      await tester.pumpAndSettle();

      expect(link.createdKinds, ['claude']);
      expect(link.goals, isEmpty, reason: 'deterministic + must NOT call sendGoal');
    });

    testWidgets('Wake on Shells & Parked calls wakeParked and does NOT call sendGoal', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);

      final pinId = link.box.snapshot.parked.first.pinId;
      await tester.drag(find.byKey(const Key('home-list')), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('toggle-shells')));
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const Key('home-list')), const Offset(0, -500));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(Key('wake-$pinId')));
      await tester.pumpAndSettle();

      expect(link.wokenPins, [pinId]);
      expect(link.goals, isEmpty, reason: 'deterministic Wake must NOT call sendGoal');
    });

    testWidgets('clean Merge on Home calls mergeWorktree and does NOT call sendGoal', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);

      final wtId = link.box.snapshot.worktrees.first.worktreeId;
      await tester.scrollUntilVisible(find.byKey(Key('merge-$wtId')), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.byKey(Key('merge-$wtId'))); // clear of the dock and the demo capsule
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('merge-$wtId')));
      await tester.pumpAndSettle();
      await _mergeFromSheet(tester);

      expect(link.mergedWorktrees, [wtId]);
      expect(link.goals, isEmpty, reason: 'clean Merge must NOT call sendGoal');
      expect(find.byKey(const Key('merge-conflict-dialog')), findsNothing);
    });

    testWidgets('conflict Merge on Home offers 1-tap escalation to Sysop (sendGoal)', (tester) async {
      final link = TestLink();
      final wt = link.box.snapshot.worktrees.first;
      link.mergeResultOverride = MergeWorktreeResult(
        serverTime: designMoment,
        seq: link.box.snapshot.headSeq,
        ok: false,
        merged: false,
        conflict: true,
        files: const ['lib/auth.dart', 'test/auth_test.dart'],
        message: 'merge conflict',
      );
      await pumpDemoApp(tester, link: link);

      await tester.scrollUntilVisible(
        find.byKey(Key('merge-${wt.worktreeId}')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(Key('merge-${wt.worktreeId}'))); // clear of the dock and the demo capsule
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('merge-${wt.worktreeId}')));
      await tester.pumpAndSettle();
      await _mergeFromSheet(tester);

      expect(link.mergedWorktrees, [wt.worktreeId]);
      expect(link.goals, isEmpty, reason: 'no goal before user taps Resolve with Sysop');
      expect(find.byKey(const Key('merge-conflict-dialog')), findsOneWidget);
      expect(find.textContaining('lib/auth.dart'), findsOneWidget);

      await tester.tap(find.byKey(const Key('merge-conflict-escalate')));
      await tester.pumpAndSettle();

      expect(link.goals, hasLength(1));
      expect(link.goals.single.$1, contains(wt.branch));
      expect(link.goals.single.$1, contains('lib/auth.dart'));
    });

    testWidgets('LensDialog renders structured DialogDescriptor and calls respondDialog', (tester) async {
      final link = TestLink();
      const dialog = DialogDescriptor(
        dialogId: 'dlg_t2_01',
        kind: DialogKind.permission,
        title: 'Run shell command',
        detail: 'git push origin feat/wave3',
        risk: Risk.medium,
        options: [
          DialogOption(id: 'allow_once', label: 'Allow once', style: DialogOptionStyle.primary),
          DialogOption(id: 'allow_session', label: 'Allow session', style: DialogOptionStyle.secondary),
          DialogOption(id: 'deny', label: 'Deny', style: DialogOptionStyle.danger),
        ],
      );
      link.box.emit(
        EventData.agentDialogOpened(const AgentDialogOpened(agentId: 't2', dialog: dialog)),
        subject: const EventSubject(agentId: 't2'),
      );
      await pumpDemoApp(tester, link: link);

      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens('t2'));
      await tester.pumpAndSettle();

      expect(find.text('Run shell command'), findsOneWidget);
      expect(find.text('git push origin feat/wave3'), findsOneWidget);
      expect(find.byKey(const Key('dialog-allow-session')), findsOneWidget, reason: 'the session option, held too');

      await tester.scrollUntilVisible(
        find.byKey(const Key('dialog-say-another')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('dialog-say-another')));
      await tester.pumpAndSettle();

      expect(link.dialogResponses, [('t2', 'deny', 'dlg_t2_01', true)], reason: 'Say another way… answers No first');
      expect(link.goals, isEmpty);
    });

    testWidgets('long-press on Sysop card offers New conversation calling resetSysop()', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);

      await tester.longPress(find.byKey(const Key('sysop-pinned-card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sysop-reset-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sysop-reset-confirm')));
      await tester.pumpAndSettle();

      expect(link.resetCount, 1);
      expect(link.goals, isEmpty);
    });
  });

  group('Wave 3 offline local persistence', () {
    test(
      're-instantiating providers with persisted storage restores Snapshot, SeenSummaries, SummaryLog, and CatchUp',
      () async {
        final cache = MemoryLocalCacheStore();
        final liveLink = TestLink();
        addTearDown(liveLink.close);

        // Session 1 (online): load snapshot, mark t2 seen, save catch-up, populate summary log.
        final container1 = ProviderContainer(
          overrides: [localCacheStoreProvider.overrideWithValue(cache), boxLinkProvider.overrideWithValue(liveLink)],
        );
        container1.listen(boxSnapshotProvider, (_, _) {});
        await container1.read(boxSnapshotProvider.future);
        final home1 = container1.read(sysopHomeProvider)!;
        final t2 = home1.agents.firstWhere((a) => a.agentId == 't2');
        expect(t2.summary, isNotNull);

        // Trigger SummaryLog build so it persists summaries.
        final log1 = container1.read(summaryLogProvider);
        expect(log1['t2'], isNotEmpty);

        // Mark t2 seen and persist catch-up.
        container1.read(seenSummariesProvider.notifier).markSeen('t2', t2.summary!.at);
        container1.read(catchUpProvider.notifier).save([t2]);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        container1.dispose();

        // Session 2 (offline): new ProviderContainer with the same cache and an offline link (snapshot == null).
        final offlineLink = _OfflineBoxLink(liveLink.meta);
        addTearDown(offlineLink.close);
        final container2 = ProviderContainer(
          overrides: [localCacheStoreProvider.overrideWithValue(cache), boxLinkProvider.overrideWithValue(offlineLink)],
        );
        addTearDown(container2.dispose);
        container2.listen(boxSnapshotProvider, (_, _) {});
        container2.listen(seenSummariesProvider, (_, _) {});
        container2.listen(summaryLogProvider, (_, _) {});
        container2.listen(catchUpProvider, (_, _) {});

        final restoredSnapshot = await container2.read(boxSnapshotProvider.future);
        // Allow async cache hydration microtasks for SeenSummaries, SummaryLog, CatchUp to complete.
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(restoredSnapshot, isNotNull, reason: 'last known snapshot restored offline');
        expect(restoredSnapshot!.agents.length, liveLink.box.snapshot.agents.length);

        final seen2 = container2.read(seenSummariesProvider);
        expect(seen2['t2'], t2.summary!.at.toUtc(), reason: 'SeenSummaries restored offline');

        final unread2 = container2.read(unreadAgentIdsProvider);
        expect(unread2, isNot(contains('t2')), reason: 'seen summary must NOT reset to new offline');

        final log2 = container2.read(summaryLogProvider);
        expect(log2['t2'], isNotEmpty, reason: 'SummaryLog restored offline');
        expect(log2['t2']!.last.text, t2.summary!.text);

        final catchUp2 = container2.read(catchUpProvider);
        expect(catchUp2.map((a) => a.agentId), ['t2'], reason: 'CatchUp restored offline');
      },
    );
  });

  group('Wave 3 resilient voice', () {
    testWidgets('retains WAV buffer on failure and Retry resends cleanly', (tester) async {
      final mic = FakeMicrophone();
      final link = TestLink()..refuse['voice'] = 'unreachable';
      await pumpDemoApp(tester, link: link, microphone: mic);

      await tester.tap(find.byKey(const Key('dock-speak')));
      await _untilRecording(tester, mic);
      mic.feed(seconds: 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('voice-send')));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      final speak = container.read(speakProvider.notifier);
      expect(link.voiceSendCalls, 1);
      expect(speak.hasPendingAudio, isTrue, reason: 'WAV buffer must be retained on failure');
      expect(find.byKey(const Key('voice-retry')), findsOneWidget);

      // Now retry (without re-recording): should succeed and clear the buffer.
      await tester.tap(find.byKey(const Key('voice-retry')));
      await tester.pumpAndSettle();

      expect(link.voiceSendCalls, 2);
      expect(speak.hasPendingAudio, isFalse, reason: 'WAV buffer cleared after confirmed send');
      expect(find.byKey(const Key('voice-retry')), findsNothing);
      expect(find.text('Sent to the sysop'), findsOneWidget);
    });

    testWidgets('transcribeVoice high confidence shows 2s Undo bar and Undo populates dock field', (tester) async {
      final mic = FakeMicrophone();
      final link = TestLink(only: {'sysop', 'summaries', 'voice.box_stt', 'voice.transcribe'})
        ..transcribeResultOverride = VoiceTranscriptResult(
          serverTime: designMoment,
          seq: const Seq('b1', 10),
          ok: true,
          text: 'Check the failing tests',
          confidence: 0.95,
          riskyHint: false,
        );
      await pumpDemoApp(tester, link: link, microphone: mic);

      await tester.tap(find.byKey(const Key('dock-speak')));
      await _untilRecording(tester, mic);
      mic.feed(seconds: 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('voice-send')));
      await tester.pump();
      await tester.pump();

      expect(link.voiceTranscribeCalls, 1);
      expect(find.byKey(const Key('voice-undo-bar')), findsOneWidget);
      expect(link.goals, isEmpty, reason: 'must wait 2s Undo window before sending');

      // Tap Undo -> cancels auto-send and moves text into dock field.
      await tester.tap(find.byKey(const Key('voice-undo')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));

      expect(link.goals, isEmpty);
      final field = tester.widget<TextField>(find.byKey(const Key('dock-field')));
      expect(field.controller!.text, 'Check the failing tests');
    });

    testWidgets('transcribeVoice low confidence populates dock field for review without auto-sending', (tester) async {
      final mic = FakeMicrophone();
      final link = TestLink(only: {'sysop', 'summaries', 'voice.box_stt', 'voice.transcribe'})
        ..transcribeResultOverride = VoiceTranscriptResult(
          serverTime: designMoment,
          seq: const Seq('b1', 10),
          ok: true,
          text: 'maybe delete branch',
          confidence: 0.55,
          riskyHint: false,
        );
      await pumpDemoApp(tester, link: link, microphone: mic);

      await tester.tap(find.byKey(const Key('dock-speak')));
      await _untilRecording(tester, mic);
      mic.feed(seconds: 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('voice-send')));
      await tester.pumpAndSettle();

      expect(link.voiceTranscribeCalls, 1);
      expect(find.byKey(const Key('voice-undo-bar')), findsNothing);
      expect(link.goals, isEmpty);
      final field = tester.widget<TextField>(find.byKey(const Key('dock-field')));
      expect(field.controller!.text, 'maybe delete branch');
    });
  });
}
