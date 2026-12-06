import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/demo_mode.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/core/security/step_up.dart';
import 'package:swarmbox/features/onboarding/application/onboarding_provider.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

/// A fresh install, the welcome seen, whose "Try the demo box" opens [link]'s story (no beat: the test plays it).
Future<void> _pumpStory(WidgetTester tester, DemoLink link, {List<Override> overrides = const []}) async {
  await pumpApp(
    tester,
    overrides: [
      pairingStoreProvider.overrideWithValue(MemoryPairingStore()),
      stepUpProvider.overrideWithValue(FakeStepUp()),
      demoLinkFactoryProvider.overrideWithValue(() => link),
      ...overrides,
    ],
  );
  await tester.tap(find.byKey(const Key('connect-try-demo')));
  await tester.pumpAndSettle();
}

/// Plays beats until the story is at [stage].
Future<void> _playUntil(WidgetTester tester, DemoStory story, DemoStoryStage stage) async {
  for (var i = 0; i < 60 && story.stage != stage; i++) {
    story.beat();
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
  expect(story.stage, stage);
}

void main() {
  test('"Try the demo box" opens the story', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final link = container.read(demoLinkFactoryProvider)();
    expect(link.story, isNotNull);
    await link.close();
  });

  testWidgets('the story pauses on the approval until it is held to allow, then goes on', (tester) async {
    final link = DemoLink.story();
    final story = link.story!;
    await _pumpStory(tester, link);
    await _playUntil(tester, story, DemoStoryStage.approval);
    final seq = link.snapshot.headSeq;
    for (var i = 0; i < 10; i++) {
      story.beat();
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect((story.stage, link.snapshot.headSeq), (DemoStoryStage.approval, seq), reason: 'it waits for you');

    await tester.tap(find.byKey(const Key('sysop-pinned-card')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('decision-primary')));
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('decision-primary'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(link.snapshot.pending.approvals, isEmpty);
    story.beat();
    expect(story.stage, DemoStoryStage.finishing);
    await tester.pumpWidget(const SizedBox());
    await link.close();
  });

  testWidgets('merged, the story ends with a sheet whose Connect your own box opens Connect', (tester) async {
    final link = DemoLink.story();
    final story = link.story!;
    await _pumpStory(tester, link);
    await _playUntil(tester, story, DemoStoryStage.approval);
    link.box.decide(link.snapshot.pending.approvals.single.approvalId, allow: true);
    await _playUntil(tester, story, DemoStoryStage.merge);
    expect(find.byKey(const Key('demo-story-connect')), findsNothing, reason: 'not before the merge');
    link.box.mergeWorktree(DemoStory.worktreeId, clean: true);
    await _playUntil(tester, story, DemoStoryStage.ended);
    await tester.tap(find.byKey(const Key('demo-story-connect')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connect-with-code')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await link.close();
  });

  testWidgets('for the store screenshots the demo shows no capsule', (tester) async {
    final link = DemoLink.story();
    await _pumpStory(tester, link, overrides: [storeShotsProvider.overrideWithValue(true)]);
    expect(find.byKey(const Key('demo-capsule')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await link.close();
  });
}
