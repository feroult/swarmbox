import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

/// Every screen at the edges a phone reaches: twice the text size, landscape, a small phone, both themes, a box with
/// long names and messages, and a box with no agent left. Each must lay out without an overflow or an exception.
const _routes = [
  Routes.sysop,
  Routes.sysopChat,
  Routes.settings,
  Routes.connection,
  '/agents/t1',
  '/agents/t2',
  '/agents/t5',
];

const _long =
    'A very long status message from an agent that keeps going and going, with a path like '
    '~/shop-api/.worktrees/a-really-long-branch-name-for-testing/src/deeply/nested/module.py and more words after it';

Future<void> _visitAll(WidgetTester tester, {required String why, List<String> routes = _routes}) async {
  final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
  for (final r in routes) {
    router.go(r);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$why: $r');
    if (r.startsWith('/agents/')) {
      final fullLandscapeTerm =
          why.contains('landscape') && find.byKey(const Key('terminal-screen')).evaluate().isNotEmpty;
      expect(
        find.byKey(fullLandscapeTerm ? const Key('terminal-accessory-bar') : const Key('lens-title')),
        findsOneWidget,
        reason: '$why: $r',
      );
    }
  }
}

Future<void> _sheets(WidgetTester tester, {required String why}) async {
  final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
  router.go(Routes.sysop);
  await tester.pumpAndSettle();
  for (final key in ['to-inbox', 'to-new-session']) {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$why: sheet $key');
    Navigator.of(tester.element(find.byType(BottomSheet).last)).pop();
    await tester.pumpAndSettle();
  }
}

void _size(WidgetTester tester, Size logical) {
  tester.view
    ..physicalSize = logical * 3
    ..devicePixelRatio = 3;
}

void main() {
  for (final flavor in SbFlavor.values) {
    for (final scale in [1.0, 2.0]) {
      for (final (name, size) in [
        ('portrait', const Size(390, 844)),
        ('landscape', const Size(844, 390)),
        ('small', const Size(320, 568)),
      ]) {
        testWidgets('every screen and sheet: ${flavor.name}, text ×$scale, $name', (tester) async {
          await pumpDemoApp(tester, flavor: flavor, textScale: scale);
          _size(tester, size);
          await tester.pumpAndSettle();
          final why = '${flavor.name} ×$scale $name';
          await _visitAll(tester, why: why);
          await _sheets(tester, why: why);
        });
      }
    }
  }

  testWidgets('long titles, messages, folders and branches', (tester) async {
    final link = await pumpDemoApp(tester, textScale: 1.3);
    final box = link.box;
    final base = box.snapshot.agents.firstWhere((a) => a.agentId == 't1');
    box.openTab(
      base.copyWith(
        agentId: 't9',
        title: 'An agent with a title far too long to fit on one line of a phone',
        cwd: '/home/agent/a/very/long/folder/name/that/does/not/end/soon/at/all/really',
        branch: 'feature/an-extremely-long-branch-name-that-goes-on',
      ),
    );
    box.setStatus('t9', AgentState.blocked, message: _long);
    box.setStatus('t1', AgentState.working, progress: 40, message: _long);
    await tester.pumpAndSettle();
    await _visitAll(tester, why: 'long texts', routes: [..._routes, '/agents/t9']);
    await _sheets(tester, why: 'long texts');
  });

  testWidgets('no agent left: every screen still opens, and says so', (tester) async {
    final link = await pumpDemoApp(tester);
    for (final a in [...link.box.snapshot.agents]) {
      link.box.closeTab(a.agentId);
    }
    await tester.pumpAndSettle();
    await _visitAll(tester, why: 'empty', routes: _routes.where((r) => !r.startsWith('/agents/')).toList());
    await _sheets(tester, why: 'empty');
    final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
    router.go('/agents/t1');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'a closed agent\'s Lens');
  });
}
