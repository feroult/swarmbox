import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/voice/application/speech_settings.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';
import '../../support/links.dart';

String _line(WidgetTester tester) {
  final f = find.byKey(const Key('dock-line'));
  if (f.evaluate().isEmpty) return '<no line; voice panel: ${find.byKey(const Key('voice-panel')).evaluate().length}>';
  return tester.widget<Text>(f).data!;
}

/// Lets the tap reach the microphone and lets the inline voice bar paint.
Future<void> _untilRecording(WidgetTester tester, FakeMicrophone mic) async {
  for (var i = 0; i < 10 && !mic.recording; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pump();
  expect(mic.recording, mic.allowed && mic.device);
}

/// Taps Speak, feeds [seconds] of sound, then taps Send (or Discard when [discard] is true).
Future<void> _speak(WidgetTester tester, FakeMicrophone mic, {double seconds = 1, bool discard = false}) async {
  await tester.tap(find.byKey(const Key('dock-speak')));
  await _untilRecording(tester, mic);
  if (!mic.recording) {
    await tester.pumpAndSettle();
    return;
  }
  mic.feed(seconds: seconds);
  await tester.pump(Duration(milliseconds: (seconds * 1000).round()));
  await tester.tap(find.byKey(Key(discard ? 'voice-discard' : 'voice-send')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('in the full-screen terminal the mic speaks to the sysop about that tab', (tester) async {
    final mic = FakeMicrophone();
    final link = await pumpDemoApp(tester, microphone: mic);
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.terminal('t5'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('terminal-speak')));
    await _untilRecording(tester, mic);
    mic.feed();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('LISTENING'), findsOneWidget);
    expect(find.byKey(const Key('shell-key-grid')), findsNothing, reason: 'the voice bar takes the keys\' place');
    await tester.tap(find.byKey(const Key('voice-send')));
    await tester.pumpAndSettle();
    final goal = link.box.snapshot.sysop!.goals.last;
    expect((goal.source, goal.targetAgentId), (GoalSource.appVoice, 't5'));
    expect(find.text('Sent to the sysop'), findsOneWidget);
    expect(find.byKey(const Key('shell-key-grid')), findsOneWidget);
  });

  testWidgets('tap Speak to record (LISTENING, target, timer), tap Send to send as a goal', (tester) async {
    final mic = FakeMicrophone();
    final link = await pumpDemoApp(tester, microphone: mic);
    await tester.tap(find.byKey(const Key('dock-speak')));
    await _untilRecording(tester, mic);
    mic.feed();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('voice-panel')), findsOneWidget);
    expect(find.text('LISTENING'), findsOneWidget);
    expect(find.text('0:01'), findsOneWidget);
    expect(find.byKey(const Key('voice-send')), findsOneWidget);
    expect(mic.recording, isTrue);
    await tester.tap(find.byKey(const Key('voice-send')));
    await tester.pumpAndSettle();
    expect(mic.recording, isFalse);
    expect(_line(tester), 'Sent to the sysop');
    final goal = link.box.snapshot.sysop!.goals.last;
    expect((goal.text, goal.source, goal.targetAgentId), (DemoLink.demoTranscript, GoalSource.appVoice, 't1'));
    expect(mic.asked, 0, reason: 'allowed already: not asked again');
  });

  testWidgets('tap Discard cancels recording and sends nothing', (tester) async {
    final mic = FakeMicrophone();
    final link = await pumpDemoApp(tester, microphone: mic);
    final goals = link.box.snapshot.sysop!.goals.length;
    await _speak(tester, mic, discard: true);
    expect(_line(tester), 'Discarded');
    expect(link.box.snapshot.sysop!.goals.length, goals);
  });

  testWidgets('tapping Send immediately (under 400 ms) says it was too short', (tester) async {
    final mic = FakeMicrophone();
    await pumpDemoApp(tester, microphone: mic);
    await tester.tap(find.byKey(const Key('dock-speak')));
    await _untilRecording(tester, mic);
    await tester.tap(find.byKey(const Key('voice-send')));
    await tester.pumpAndSettle();
    expect(_line(tester), 'Too short: say a few words, then send');
  });

  testWidgets('the microphone refused: says so, records nothing, and Settings opens the phone\'s page', (tester) async {
    final mic = FakeMicrophone(allowed: false);
    var opened = 0;
    await pumpDemoApp(
      tester,
      microphone: mic,
      overrides: [openMicSettingsProvider.overrideWithValue(() async => opened++)],
    );
    await _speak(tester, mic);
    expect(_line(tester), 'Microphone access is off for SwarmBox');
    expect(mic.recording, isFalse);
    await tester.tap(find.byKey(const Key('voice-mic-settings')));
    expect(opened, 1);
  });

  testWidgets('refused where there is no settings page (the web): the line says where to allow it', (tester) async {
    final mic = FakeMicrophone(allowed: false);
    await pumpDemoApp(tester, microphone: mic, overrides: [openMicSettingsProvider.overrideWithValue(null)]);
    await _speak(tester, mic);
    expect(_line(tester), startsWith('Microphone access is off for SwarmBox. Allow it in the browser'));
    expect(find.byKey(const Key('voice-mic-settings')), findsNothing);
  });

  testWidgets('a device without a microphone says so, not that it was refused', (tester) async {
    final mic = FakeMicrophone(device: false);
    await pumpDemoApp(tester, microphone: mic);
    await _speak(tester, mic);
    expect(_line(tester), 'No microphone on this device');
  });

  testWidgets('nothing heard, nobody listening, busy: each in words, inline', (tester) async {
    final mic = FakeMicrophone();
    final link = TestLink();
    await pumpDemoApp(tester, link: link, microphone: mic);
    for (final (state, words) in [
      (VoiceState.nothingHeard, 'Nothing heard: nothing was sent'),
      (VoiceState.noListener, 'Nobody is listening: the sysop is not running'),
      (VoiceState.busy, 'The sysop is busy: try again in a moment'),
    ]) {
      link.voiceAnswer = state;
      await _speak(tester, mic);
      expect(_line(tester), words);
      expect(find.byType(AlertDialog), findsNothing);
    }
  });

  testWidgets('a box without the voice service: voice unavailable', (tester) async {
    final mic = FakeMicrophone();
    final link = TestLink()..refuse['voice'] = 'voice_unavailable';
    await pumpDemoApp(tester, link: link, microphone: mic);
    await _speak(tester, mic);
    expect(_line(tester), 'This box has no voice service');
  });

  testWidgets('without voice.box_stt Speak is disabled, and a tap says why', (tester) async {
    final mic = FakeMicrophone();
    await pumpDemoApp(
      tester,
      link: TestLink(only: {'sysop'}),
      microphone: mic,
    );
    await tester.tap(find.byKey(const Key('dock-speak')));
    await tester.pumpAndSettle();
    expect(_line(tester), 'This box has no voice service');
    expect(mic.asked, 0);
  });

  testWidgets('it stops by itself at 60 s and sends', (tester) async {
    final mic = FakeMicrophone();
    final link = await pumpDemoApp(tester, microphone: mic);
    await tester.tap(find.byKey(const Key('dock-speak')));
    await _untilRecording(tester, mic);
    mic.feed();
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(mic.recording, isFalse);
    expect(link.box.snapshot.sysop!.goals.last.text, DemoLink.demoTranscript);
  });
}
