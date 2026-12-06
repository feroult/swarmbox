import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

/// Links printed in a terminal: a tap opens one, a long press gives its action sheet; a tap beside them still types.
class _Actions extends LinkActions {
  final done = <(String, String)>[];

  @override
  Future<bool> openInApp(String url) async {
    done.add(('in-app', url));
    return true;
  }

  @override
  Future<void> copy(String text) async => done.add(('copy', text));

  @override
  Future<void> share(String text, {Rect? origin}) async => done.add(('share', text));
}

const _url = 'https://swarmbox.dev/docs';
const _line = 'see $_url or ~/w/NOTES.md now';

Future<(_Actions, TestLink)> _open(WidgetTester tester, String route, {bool files = true}) async {
  final actions = _Actions();
  final box = FakeBox.design(clock: () => designMoment);
  final link = TestLink(box: box, only: files ? null : box.meta.capabilities.difference({'files'}))
    ..screenAs = ([_line], null);
  await pumpDemoApp(tester, link: link, overrides: [linkActionsProvider.overrideWithValue(actions)]);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(route);
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 800)); // the terminal's first size, told and settled
  return (actions, link);
}

/// Where [part] of the screen's text is drawn, in global coordinates.
Offset _at(WidgetTester tester, String part) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: find.byKey(const Key('lens-screen-text')), matching: find.byType(RichText)),
  );
  final start = paragraph.text.toPlainText().indexOf(part);
  final box = paragraph.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + part.length)).first;
  return paragraph.localToGlobal(box.toRect().center);
}

void main() {
  testWidgets('a tap on a URL opens it in the browser view at once, with no sheet', (tester) async {
    final (actions, _) = await _open(tester, Routes.lens('t5'));
    await tester.tapAt(_at(tester, 'swarmbox.dev'));
    await tester.pumpAndSettle();
    expect(actions.done, [('in-app', _url)]);
    expect(find.byKey(const Key('link-sheet')), findsNothing);
  });

  testWidgets('a long press on a URL gives its action sheet, and Copy copies it', (tester) async {
    final (actions, _) = await _open(tester, Routes.lens('t5'));
    await tester.longPressAt(_at(tester, 'swarmbox.dev'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('link-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('link-copy')));
    await tester.pumpAndSettle();
    expect(actions.done, [('copy', _url)]);
    expect(find.byKey(const Key('link-sheet')), findsNothing);
  });

  testWidgets('a tap on a path gives its sheet while the box serves no files: no viewer, Share', (tester) async {
    final (actions, _) = await _open(tester, Routes.lens('t5'), files: false);
    await tester.tapAt(_at(tester, 'NOTES.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('link-open')), findsNothing);
    expect(find.byKey(const Key('link-open-viewer')), findsNothing);
    await tester.tap(find.byKey(const Key('link-share')));
    await tester.pumpAndSettle();
    expect(actions.done, [('share', '~/w/NOTES.md')]);
  });

  testWidgets('a tap on a path opens the file viewer when the box serves files', (tester) async {
    await _open(tester, Routes.lens('t5'));
    await tester.tapAt(_at(tester, 'NOTES.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('file-viewer')), findsOneWidget);
    expect(find.byKey(const Key('link-sheet')), findsNothing);
  });

  testWidgets('Tell the sysop about a path sends it as a goal about the tab', (tester) async {
    final (_, link) = await _open(tester, Routes.lens('t5'));
    await tester.longPressAt(_at(tester, 'NOTES.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('link-tell-sysop')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('link-tell-input')), '~/w/NOTES.md summarise it');
    await tester.tap(find.byKey(const Key('link-tell-send')));
    await tester.pumpAndSettle();
    expect(link.goals.last, ('~/w/NOTES.md summarise it', 't5'));
  });

  testWidgets('a tap beside the links still puts the keyboard up', (tester) async {
    await _open(tester, Routes.lens('t5'));
    await tester.tapAt(_at(tester, 'see'));
    await tester.pump();
    expect(find.byKey(const Key('link-sheet')), findsNothing);
    final field = tester.widget<EditableText>(
      find.descendant(of: find.byKey(const Key('shell-input')), matching: find.byType(EditableText)),
    );
    expect(field.focusNode.hasFocus, isTrue);
  });

  testWidgets('a long press beside the links is the text selection\'s, not a sheet', (tester) async {
    await _open(tester, Routes.lens('t5'));
    await tester.longPressAt(_at(tester, 'see'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('link-sheet')), findsNothing);
    expect(find.text('Copy'), findsOneWidget, reason: "the system selection's toolbar");
  });

  testWidgets("the Lens's terminal preview: a tap opens a URL, a tap beside it the terminal", (tester) async {
    final (actions, _) = await _open(tester, Routes.lens('t3'));
    await tester.tapAt(_at(tester, 'swarmbox.dev'));
    await tester.pumpAndSettle();
    expect(actions.done, [('in-app', _url)]);
    await tester.tapAt(_at(tester, 'now'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
  });
}
