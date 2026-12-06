import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_en.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show AgentState, PulseKind;

import '../support/app_harness.dart';
import '../support/links.dart';

/// The design's box with a stuck tab (`tg2`, `?demo=states`), its interrupts counted.
class _Link extends TestLink {
  _Link({super.health}) : super(box: FakeBox.design(clock: () => designMoment)..addStateGallery());

  final interrupts = <String>[];

  @override
  Future<void> interruptAgent(String agentId) async {
    interrupts.add(agentId);
    return super.interruptAgent(agentId);
  }
}

/// The Lens's status strip and the stuck sheet (mobile plan M72).
void main() {
  final l10n = AppLocalizationsEn();

  Future<_Link> lens(WidgetTester tester, String agentId, {LinkHealth health = LinkHealth.live}) async {
    final link = _Link(health: health);
    await pumpDemoApp(tester, link: link);
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens(agentId));
    await tester.pumpAndSettle();
    return link;
  }

  Future<_Link> stuckSheet(WidgetTester tester) async {
    final link = await lens(tester, 'tg2');
    await tester.tap(find.byKey(const Key('lens-state')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stuck-sheet')), findsOneWidget);
    return link;
  }

  Future<void> choose(WidgetTester tester, String action) async {
    await tester.tap(find.byKey(Key('stuck-$action')));
    await tester.pumpAndSettle();
  }

  testWidgets('the stuck strip is a 48 px button with a chevron and a hint', (tester) async {
    await lens(tester, 'tg2');
    final strip = find.byKey(const Key('lens-state'));
    expect(find.descendant(of: strip, matching: find.byKey(const Key('status-strip-chevron'))), findsOneWidget);
    expect(tester.getSize(strip).height, greaterThanOrEqualTo(48));
    expect(tester.getSemantics(strip), isSemantics(isButton: true, hint: l10n.lensStuckHint));
  });

  testWidgets('a stuck agent with no summary says to open its terminal', (tester) async {
    await lens(tester, 'tg2');
    expect(find.text(l10n.summaryNoneStuck), findsOneWidget);
  });

  testWidgets('Nudge sends one Enter into the stuck tab', (tester) async {
    final link = await stuckSheet(tester);
    await choose(tester, 'nudge');
    expect(link.sends, [('tg2', true, '{Enter}')]);
    expect(find.byKey(const Key('stuck-sheet')), findsNothing);
  });

  testWidgets('Ask the sysop sends it a goal about the tab', (tester) async {
    final link = await stuckSheet(tester);
    await choose(tester, 'ask');
    expect(link.goals, [(l10n.stuckAskGoal('Schema Migration'), 'tg2')]);
  });

  testWidgets('Interrupt asks first: Cancel sends nothing, Interrupt interrupts', (tester) async {
    final link = await stuckSheet(tester);
    await choose(tester, 'interrupt');
    expect(find.byKey(const Key('stuck-interrupt-confirm')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(link.interrupts, isEmpty);

    await tester.tap(find.byKey(const Key('lens-state')));
    await tester.pumpAndSettle();
    await choose(tester, 'interrupt');
    await tester.tap(find.byKey(const Key('stuck-interrupt-yes')));
    await tester.pumpAndSettle();
    expect(link.interrupts, ['tg2']);
  });

  testWidgets('Open terminal opens its terminal full screen', (tester) async {
    await stuckSheet(tester);
    await choose(tester, 'open');
    expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
  });

  testWidgets('the home card\'s "Why it may be stuck" opens the same sheet', (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await tester.scrollUntilVisible(
      find.byKey(const Key('home-next-tg2')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('home-next-tg2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-next-tg2')));
    await tester.pumpAndSettle();
    await choose(tester, 'nudge');
    expect(link.sends, [('tg2', true, '{Enter}')]);
  });

  testWidgets('offline, what needs the box cannot be chosen; the terminal still opens', (tester) async {
    final link = await lens(tester, 'tg2', health: LinkHealth.degraded);
    await tester.tap(find.byKey(const Key('lens-state')));
    await tester.pumpAndSettle();
    await choose(tester, 'nudge');
    await choose(tester, 'interrupt');
    expect(link.sends, isEmpty);
    expect(find.byKey(const Key('stuck-interrupt-confirm')), findsNothing);
    await choose(tester, 'open');
    expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
  });

  testWidgets('offline, a working agent\'s strip says when it was last seen so, with no bar and no live line', (
    tester,
  ) async {
    final link = await lens(tester, 't1', health: LinkHealth.degraded);
    link.box.pulse('t1', PulseKind.test, 'pytest -q (118/142)', progress: 83);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-state')), findsNothing);
    expect(find.text(l10n.lensLastSeenTime(l10n.lensLastSeenWorkingAt(83), designMoment.toLocal())), findsOneWidget);
    expect(find.byKey(const ValueKey('lens-pulse')), findsNothing);
  });

  testWidgets('when the strip\'s progress moves, the terminal card reads the screen again at once', (tester) async {
    final link = await lens(tester, 't1');
    final before = link.screenReads;
    link.box.setStatus('t1', AgentState.working, progress: 90, message: 'pytest -q · 128 of 142');
    await tester.pump();
    await tester.pump();
    expect(link.screenReads, greaterThan(before));
  });
}
