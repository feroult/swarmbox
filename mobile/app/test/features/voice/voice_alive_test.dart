import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/features/settings/domain/box_settings_info.dart';
import 'package:swarmbox/features/voice/application/speech_settings.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';
import '../../support/links.dart';

/// Speak, alive (M78): the recording bar, its slide to discard, its haptic ticks, its language, and the Lens's long
/// press that speaks straight to the agent.

String _line(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('dock-line'))).data!;

Future<void> _untilRecording(WidgetTester tester, FakeMicrophone mic) async {
  for (var i = 0; i < 10 && !mic.recording; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pump();
}

Future<void> _tapSpeak(WidgetTester tester, FakeMicrophone mic) async {
  await tester.tap(find.byKey(const Key('dock-speak')));
  await _untilRecording(tester, mic);
  mic.feed();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _openLens(WidgetTester tester, String agentId) async {
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens(agentId));
  await tester.pumpAndSettle();
}

/// Holds the mic (a long press), speaks a second, slides [slide] to the left, and lets go.
Future<void> _hold(WidgetTester tester, FakeMicrophone mic, {double slide = 0}) async {
  final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('dock-speak'))));
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  await _untilRecording(tester, mic);
  mic.feed();
  await tester.pump(const Duration(seconds: 1));
  if (slide != 0) {
    await gesture.moveBy(Offset(-slide, 0));
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
  await tester.pump();
}

TestLink _transcribing() => TestLink(only: {'sysop', 'summaries', 'voice.box_stt', 'voice.transcribe'})
  ..transcribeResultOverride = VoiceTranscriptResult(
    serverTime: designMoment,
    seq: const Seq('b1', 10),
    ok: true,
    text: 'run the tests again',
    confidence: 0.95,
    riskyHint: false,
  );

void main() {
  testWidgets('under reduced motion a still meter, live bars otherwise', (tester) async {
    final mic = FakeMicrophone();
    await pumpDemoApp(tester, microphone: mic);
    await _tapSpeak(tester, mic);
    expect(find.byKey(const Key('voice-level-meter')), findsOneWidget);
    expect(find.byKey(const Key('voice-level-bars')), findsNothing);

    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('voice-level-bars')), findsOneWidget);
    expect(find.byKey(const Key('voice-level-meter')), findsNothing);
    await tester.tap(find.byKey(const Key('voice-discard')));
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('a tick when the recording starts and another when it stops', (tester) async {
    final mic = FakeMicrophone();
    final haptics = RecordingHaptics();
    await pumpDemoApp(tester, microphone: mic, overrides: [hapticEngineProvider.overrideWithValue(haptics)]);
    await _tapSpeak(tester, mic);
    expect(haptics.played, [SbHaptic.medium]);
    await tester.tap(find.byKey(const Key('voice-send')));
    await tester.pumpAndSettle();
    expect(haptics.played, [SbHaptic.medium, SbHaptic.light]);
  });

  testWidgets('the box\'s agents\' language is a small label on the bar; none where the box does not say', (
    tester,
  ) async {
    final mic = FakeMicrophone();
    final language = StateProvider<BoxLanguage?>((_) => BoxLanguage.portuguese);
    await pumpDemoApp(
      tester,
      microphone: mic,
      overrides: [speechLanguageProvider.overrideWith((ref) => ref.watch(language))],
    );
    await _tapSpeak(tester, mic);
    expect(
      tester
          .widget<Text>(find.descendant(of: find.byKey(const Key('voice-language')), matching: find.byType(Text)))
          .data,
      'PT-BR',
    );

    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(language.notifier).state = null;
    await tester.pump();
    expect(find.byKey(const Key('voice-language')), findsNothing);
    await tester.tap(find.byKey(const Key('voice-discard')));
    await tester.pumpAndSettle();
  });

  testWidgets('a tapped recording is swiped away to discard: nothing is sent', (tester) async {
    final mic = FakeMicrophone();
    final link = await pumpDemoApp(tester, microphone: mic);
    final goals = link.box.snapshot.sysop!.goals.length;
    await _tapSpeak(tester, mic);
    await tester.drag(find.byKey(const Key('voice-panel')), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(_line(tester), 'Discarded');
    expect(mic.recording, isFalse);
    expect(link.box.snapshot.sysop!.goals.length, goals);
  });

  testWidgets('a short swipe springs back and keeps recording', (tester) async {
    final mic = FakeMicrophone();
    await pumpDemoApp(tester, microphone: mic);
    await _tapSpeak(tester, mic);
    await tester.drag(find.byKey(const Key('voice-panel')), const Offset(-30, 0));
    await tester.pump();
    expect(mic.recording, isTrue);
    expect(find.byKey(const Key('voice-send')), findsOneWidget);
    await tester.tap(find.byKey(const Key('voice-discard')));
    await tester.pumpAndSettle();
  });

  testWidgets('on the Lens a long press on the mic speaks straight to that agent', (tester) async {
    final mic = FakeMicrophone();
    final link = _transcribing();
    await pumpDemoApp(tester, link: link, microphone: mic);
    await _openLens(tester, 't1');
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('dock-speak'))));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await _untilRecording(tester, mic);
    mic.feed();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('SPEAK TO'), findsOneWidget);
    expect(find.byKey(const Key('voice-send')), findsNothing, reason: 'held: letting go sends');
    await gesture.up();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('voice-undo-bar')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(link.sends.last, ('t1', false, 'run the tests again'));
    expect(link.goals, isEmpty, reason: 'not through the sysop');
    expect(_line(tester), "Typed into the agent's terminal");
  });

  testWidgets('held on the Lens, sliding left past the line and letting go discards', (tester) async {
    final mic = FakeMicrophone();
    final link = _transcribing();
    await pumpDemoApp(tester, link: link, microphone: mic);
    await _openLens(tester, 't1');
    await _hold(tester, mic, slide: 120);
    await tester.pumpAndSettle();
    expect(_line(tester), 'Discarded');
    expect(link.voiceTranscribeCalls, 0);
    expect(link.sends, isEmpty);
  });

  testWidgets('a box that cannot write speech down: the long press says so in words', (tester) async {
    final mic = FakeMicrophone();
    final link = TestLink(only: {'sysop', 'summaries', 'voice.box_stt'});
    await pumpDemoApp(tester, link: link, microphone: mic);
    await _openLens(tester, 't1');
    await _hold(tester, mic);
    await tester.pumpAndSettle();
    expect(_line(tester), startsWith("This box can't write speech down for an agent"));
    expect(link.voiceSendCalls, 0);
  });
}
