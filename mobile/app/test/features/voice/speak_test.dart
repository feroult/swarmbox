import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';
import '../../support/links.dart';

String _line(WidgetTester tester) {
  final f = find.byKey(const Key('dock-line'));
  if (f.evaluate().isEmpty) return '<no line; voice panel: ${find.byKey(const Key('voice-panel')).evaluate().length}>';
  return tester.widget<Text>(f).data!;
}

/// Lets the press reach the microphone.
Future<void> _untilRecording(WidgetTester tester, FakeMicrophone mic) async {
  for (var i = 0; i < 10 && !mic.recording; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(mic.recording, mic.allowed);
}

/// Holds Speak, feeds [seconds] of sound, slides left by [slide], lets go.
Future<void> _speak(WidgetTester tester, FakeMicrophone mic, {double seconds = 1, double slide = 0}) async {
  final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('dock-speak'))));
  await _untilRecording(tester, mic);
  mic.feed(seconds: seconds);
  await tester.pump(Duration(milliseconds: (seconds * 1000).round()));
  if (slide != 0) {
    await gesture.moveBy(Offset(slide, 0));
    await tester.pump();
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hold: the panel of screen 02 (LISTENING, the target, the time); release: sent as a goal', (
    tester,
  ) async {
    final mic = FakeMicrophone();
    final link = await pumpDemoApp(tester, microphone: mic);
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('dock-speak'))));
    await _untilRecording(tester, mic);
    mic.feed();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('voice-panel')), findsOneWidget);
    expect(find.text('LISTENING'), findsOneWidget);
    expect(find.text('0:01'), findsOneWidget);
    expect(find.text('release to send · ← discard'), findsOneWidget);
    expect(mic.recording, isTrue);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(mic.recording, isFalse);
    expect(_line(tester), 'Sent to the sysop');
    final goal = link.box.snapshot.sysop!.goals.last;
    expect((goal.text, goal.source, goal.targetAgentId), (DemoLink.demoTranscript, GoalSource.appVoice, 't1'));
    expect(mic.asked, 0, reason: 'allowed already: not asked again');
  });

  testWidgets('slide left: RELEASE TO DISCARD, and nothing is sent', (tester) async {
    final mic = FakeMicrophone();
    final link = await pumpDemoApp(tester, microphone: mic);
    final goals = link.box.snapshot.sysop!.goals.length;
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('dock-speak'))));
    await _untilRecording(tester, mic);
    mic.feed();
    await tester.pump(const Duration(seconds: 1));
    await gesture.moveBy(const Offset(-120, 0));
    await tester.pump();
    expect(find.text('RELEASE TO DISCARD'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_line(tester), 'Discarded');
    expect(link.box.snapshot.sysop!.goals.length, goals);
  });

  testWidgets('a tap is not a recording: it says to hold', (tester) async {
    final mic = FakeMicrophone();
    await pumpDemoApp(tester, microphone: mic);
    await tester.tap(find.byKey(const Key('dock-speak')));
    await tester.pumpAndSettle();
    expect(_line(tester), 'Hold Speak to talk');
  });

  testWidgets('the microphone refused: says how to allow it, and records nothing', (tester) async {
    final mic = FakeMicrophone(allowed: false);
    await pumpDemoApp(tester, microphone: mic);
    await _speak(tester, mic);
    expect(_line(tester), startsWith('SwarmBox cannot use the microphone. Allow it in'));
    expect(mic.recording, isFalse);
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
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('dock-speak'))));
    await _untilRecording(tester, mic);
    mic.feed();
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(mic.recording, isFalse);
    expect(link.box.snapshot.sysop!.goals.last.text, DemoLink.demoTranscript);
    await gesture.up();
    await tester.pumpAndSettle();
  });
}
