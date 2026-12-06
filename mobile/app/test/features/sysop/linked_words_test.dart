import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/agent_detail/presentation/lens_screen.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../support/app_harness.dart';
import '../../support/links.dart';

/// What the sysop's words and a tab's summaries name is usable: tabs as chips that open their Lens, paths and web
/// addresses as links (M05's tap and sheet), test results in quiet colours.
class _Actions extends LinkActions {
  final opened = <String>[];

  @override
  Future<bool> openInApp(String url) async {
    opened.add(url);
    return true;
  }
}

void _go(WidgetTester tester, String route) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(route);

/// The sysop's [reply] to a goal, on the conversation screen.
Future<(TestLink, _Actions, Finder)> _reply(
  WidgetTester tester,
  String reply, {
  void Function(TestLink)? before,
}) async {
  final actions = _Actions();
  final link = TestLink();
  await pumpDemoApp(tester, link: link, overrides: [linkActionsProvider.overrideWithValue(actions)]);
  before?.call(link);
  await tester.pumpAndSettle();
  final goal = link.box.sendGoal('what is everyone doing?');
  link.box.endGoal(goal.goalId, GoalState.done, reply: reply);
  _go(tester, Routes.sysopChat);
  await tester.pumpAndSettle();
  return (link, actions, find.byKey(Key('reply-${goal.goalId}')));
}

/// Where [part] is drawn among the paragraphs under [within], in global coordinates.
Offset _at(WidgetTester tester, Finder within, String part) {
  for (final p in tester.renderObjectList<RenderParagraph>(
    find.descendant(of: within, matching: find.byType(RichText)),
  )) {
    final start = p.text.toPlainText().indexOf(part);
    if (start < 0) continue;
    final box = p.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + part.length)).first;
    return p.localToGlobal(box.toRect().center);
  }
  throw StateError('no "$part" drawn');
}

void main() {
  testWidgets('a tab named in a reply is a chip, and a tap opens its Lens', (tester) async {
    final (_, _, reply) = await _reply(tester, 'Backoff Cap (t2) waits for you.');
    final chip = find.descendant(of: reply, matching: find.byKey(const Key('tab-ref-t2')));
    expect(chip, findsOneWidget, reason: 'the name and the id are one chip');
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.byType(LensScreen), findsOneWidget);
  });

  testWidgets('a closed tab\'s chip is dimmed, and one this app never saw is only words', (tester) async {
    final (_, _, reply) = await _reply(tester, '`t3` closed, and t9 too.', before: (l) => l.box.closeTab('t3'));
    final closed = find.descendant(of: reply, matching: find.byKey(const Key('tab-ref-t3')));
    expect(closed, findsOneWidget);
    expect(tester.widget<Opacity>(find.ancestor(of: closed, matching: find.byType(Opacity)).first).opacity, 0.5);
    expect(find.descendant(of: reply, matching: find.byKey(const Key('tab-ref-t9'))), findsNothing);
    expect(find.descendant(of: reply, matching: find.text('t9')), findsOneWidget);
  });

  testWidgets('a web address in a reply opens in the browser view; a path, in the viewer', (tester) async {
    final (_, actions, reply) = await _reply(tester, 'See https://swarmbox.dev/docs and ~/shop-api/README.md.');
    await tester.tapAt(_at(tester, reply, 'swarmbox.dev'));
    await tester.pumpAndSettle();
    expect(actions.opened, ['https://swarmbox.dev/docs']);
    await tester.tapAt(_at(tester, reply, 'README.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('file-viewer')), findsOneWidget);
  });

  testWidgets('a long press on a path in a reply gives its action sheet', (tester) async {
    final (_, _, reply) = await _reply(tester, 'Read `~/shop-api/README.md` first.');
    await tester.longPressAt(_at(tester, reply, 'README.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('link-sheet')), findsOneWidget);
    expect(find.byKey(const Key('link-open-viewer')), findsOneWidget);
  });

  testWidgets('test results are in quiet colours: a pass green, a failure red', (tester) async {
    final (_, _, reply) = await _reply(tester, 'Ran them: 24 passed, 3 failed.');
    final c = SbColors.of(tester.element(reply));
    final spans = <TextSpan>[];
    tester.widget<RichText>(find.descendant(of: reply, matching: find.byType(RichText)).first).text.visitChildren((s) {
      if (s is TextSpan && s.text != null) spans.add(s);
      return true;
    });
    expect(spans.singleWhere((s) => s.text == '24 passed').style?.color, c.success);
    expect(spans.singleWhere((s) => s.text == '3 failed').style?.color, c.danger);
  });

  testWidgets('a summary in the Lens links its paths, against the tab\'s folder, and other tabs, not itself', (
    tester,
  ) async {
    final link = TestLink();
    await pumpDemoApp(tester, link: link);
    final s = link.box.agent('t1').summary!;
    link.box.setSummary('t1', s.copyWith(text: 'Auth Retry Fix waits on Rate Limits; notes in docs/retry.md'));
    _go(tester, Routes.lens('t1'));
    await tester.pumpAndSettle();
    final text = find.byKey(const Key('lens-summary-text'));
    expect(find.descendant(of: text, matching: find.byKey(const Key('tab-ref-t4'))), findsOneWidget);
    expect(find.descendant(of: text, matching: find.byKey(const Key('tab-ref-t1'))), findsNothing);
    await tester.longPressAt(_at(tester, text, 'retry.md'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('link-sheet-target'))).data,
      '~/shop-api/.worktrees/auth-retry/docs/retry.md',
    );
  });
}
