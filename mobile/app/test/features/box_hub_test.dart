import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/hub/presentation/box_hub_screen.dart';
import 'package:swarmbox/features/settings/presentation/settings_screen.dart';
import 'package:swarmbox/features/sysop/presentation/sysop_head.dart';
import 'package:swarmbox/features/sysop/presentation/sysop_screen.dart';
import 'package:swarmbox/features/worktrees/presentation/worktree_screen.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

/// A router opened at the hub, with a stand-in screen at each of the hub's destinations that other tasks build
/// (Previews, Usage, Files), or without them.
GoRouter _routerAtHub({bool destinations = true}) => GoRouter(
  initialLocation: Routes.box,
  routes: [
    GoRoute(
      path: Routes.sysop,
      builder: (context, state) => const SysopScreen(),
      routes: [
        GoRoute(path: Routes.box.substring(1), builder: (context, state) => const BoxHubScreen()),
        GoRoute(path: Routes.settings.substring(1), builder: (context, state) => const SettingsScreen()),
        if (destinations)
          for (final path in [Routes.previews, Routes.usage, Routes.filesBrowse])
            GoRoute(
              path: path.substring(1),
              builder: (context, state) => Scaffold(body: Text('screen $path')),
            ),
      ],
    ),
  ],
);

/// The demo box, without the capabilities in [without].
DemoLink _demoWithout(Set<String> without) {
  final design = FakeBox.design(clock: () => designMoment);
  return DemoLink(
    box: FakeBox(
      snapshot: design.snapshot,
      meta: design.meta.copyWith(capabilities: design.meta.capabilities.difference(without)),
      clock: () => designMoment,
    ),
  );
}

String _headSub(WidgetTester tester) => tester
    .widget<RichText>(find.descendant(of: find.byKey(const Key('head-sub')), matching: find.byType(RichText)))
    .text
    .toPlainText();

/// Scrolls the screen's list until [key] is on screen, then taps it.
Future<void> _tapRow(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 200, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Every row key built while the screen's list is scrolled from top to bottom.
Future<Set<String>> _rowsSeen(WidgetTester tester, Iterable<String> keys) async {
  final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
  final seen = <String>{};
  while (true) {
    seen.addAll(keys.where((k) => find.byKey(Key(k)).evaluate().isNotEmpty));
    if (position.pixels >= position.maxScrollExtent) return seen;
    position.jumpTo((position.pixels + 300).clamp(0, position.maxScrollExtent));
    await tester.pumpAndSettle();
  }
}

void main() {
  group('the head', () {
    testWidgets('has only Inbox and New session as actions, both 48 px, and no gear', (tester) async {
      await pumpDemoApp(tester);
      expect(find.byKey(const Key('to-settings')), findsNothing);
      for (final key in const [Key('to-inbox'), Key('to-new-session')]) {
        final size = tester.getSize(find.byKey(key));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('a phone shows every count; narrower, shells give way first, then busy; never an ellipsis', (
      tester,
    ) async {
      await pumpDemoApp(tester);
      expect(_headSub(tester), '4 agents · 2 busy · 2 shells');
      expect(find.byKey(const Key('head-mark')), findsOneWidget, reason: 'DEMO is a chip beside the name');
      final seen = <String>[];
      for (var width = 420.0; width >= 280; width -= 5) {
        tester.view.physicalSize = Size(width * 3, 700 * 3);
        await tester.pumpAndSettle();
        if (seen.isEmpty || seen.last != _headSub(tester)) seen.add(_headSub(tester));
      }
      expect(seen, ['4 agents · 2 busy · 2 shells', '4 agents · 2 busy', '4 agents']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at 200 % text the last part left stays on one line', (tester) async {
      await pumpDemoApp(tester, textScale: 2);
      tester.view.physicalSize = const Size(320 * 3, 700 * 3);
      await tester.pumpAndSettle();
      expect(_headSub(tester), '4 agents');
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byKey(const Key('head-sub')), matching: find.byType(RichText)),
      );
      expect(paragraph.maxLines, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a screen reader hears the box and its whole status as one sentence, even the parts that gave way', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpDemoApp(tester);
      tester.view.physicalSize = const Size(320 * 3, 700 * 3);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byKey(const Key('head-link'))),
        matchesSemantics(
          label: 'devbox, 4 agents, 2 busy, 2 shells, DEMO',
          hint: 'Opens the box',
          isButton: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('a tap on the box opens the hub, and Settings is reached through it', (tester) async {
      await pumpDemoApp(tester);
      await tester.tap(find.byKey(const Key('head-link')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('box-hub')), findsOneWidget);
      await _tapRow(tester, 'hub-settings');
      expect(find.byKey(const Key('settings')), findsOneWidget);
      await tester.tap(find.byKey(const Key('back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('head-title')), findsOneWidget);
    });

    for (final flavor in SbFlavor.values) {
      testWidgets('golden in ${flavor.label}', (tester) async {
        await pumpDemoApp(tester, flavor: flavor);
        await expectLater(find.byType(SysopHead), matchesGoldenFile('goldens/sysop_head.${flavor.name}.png'));
      });
    }
  });

  group('the Box hub', () {
    testWidgets('the connection row says the link and opens Connection', (tester) async {
      await pumpDemoApp(tester);
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.box);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('hub-connection')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.descendant(of: find.byKey(const Key('hub-connection')), matching: find.text('Live')), findsOne);
      await _tapRow(tester, 'hub-connection');
      expect(find.byKey(const Key('connection-state')), findsOneWidget);
    });

    testWidgets('a row whose screen the app does not have yet is not shown', (tester) async {
      await pumpDemoApp(tester, overrides: [routerProvider.overrideWithValue(_routerAtHub(destinations: false))]);
      expect(find.byKey(const Key('box-hub')), findsOneWidget);
      for (final key in const ['hub-previews', 'hub-usage', 'hub-files']) {
        expect(find.byKey(Key(key)), findsNothing);
      }
    });

    testWidgets('Previews with its live count, Usage with today\'s spend, Files: each opens its screen', (
      tester,
    ) async {
      await pumpDemoApp(tester, overrides: [routerProvider.overrideWithValue(_routerAtHub())]);
      expect(
        find.descendant(
          of: find.byKey(const Key('hub-previews')),
          matching: find.byKey(const Key('hub-previews-live')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(const Key('hub-usage')), matching: find.textContaining(' today')),
        findsOne,
      );
      for (final (key, path) in const [
        ('hub-previews', Routes.previews),
        ('hub-usage', Routes.usage),
        ('hub-files', Routes.filesBrowse),
      ]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        expect(find.text('screen $path'), findsOneWidget);
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a row the box does not serve is not shown', (tester) async {
      await pumpDemoApp(
        tester,
        link: _demoWithout(const {'previews', 'files'}),
        overrides: [routerProvider.overrideWithValue(_routerAtHub())],
      );
      final seen = await _rowsSeen(tester, const ['hub-previews', 'hub-files', 'hub-usage', 'hub-settings']);
      expect(seen, {'hub-usage', 'hub-settings'});
    });

    testWidgets('the header says the box, its state in words and its release', (tester) async {
      await pumpDemoApp(tester, overrides: [routerProvider.overrideWithValue(_routerAtHub())]);
      final header = find.byKey(const Key('hub-header'));
      expect(find.descendant(of: header, matching: find.text('devbox')), findsOne);
      expect(find.descendant(of: header, matching: find.textContaining('Live')), findsOne);
      expect(find.descendant(of: header, matching: find.textContaining('SwarmBox ')), findsOne);
    });

    testWidgets('every row of the box is reachable by scrolling: on the box, admin, settings, facts, connection', (
      tester,
    ) async {
      await pumpDemoApp(tester);
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.box);
      await tester.pumpAndSettle();
      const rows = [
        'hub-previews',
        'hub-usage',
        'hub-files',
        'hub-worktrees',
        'hub-admin',
        'box-settings',
        'box-facts',
        'hub-connection',
        'hub-address',
        'hub-api',
        'hub-settings',
      ];
      expect(await _rowsSeen(tester, rows), rows.toSet());
    });

    testWidgets('Worktrees offers the box\'s worktrees in a sheet, and the one chosen opens its screen', (
      tester,
    ) async {
      await pumpDemoApp(tester);
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.box);
      await tester.pumpAndSettle();
      await _tapRow(tester, 'hub-worktrees');
      final choice = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('hub-worktree-'),
      );
      expect(choice, findsWidgets);
      await tester.tap(choice.first);
      await tester.pumpAndSettle();
      expect(find.byType(WorktreeScreen), findsOneWidget);
    });
  });
}
