import 'dart:async';

import 'package:flutter/rendering.dart' show RenderImage;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/features/files/application/folder_browser.dart';
import 'package:swarmbox/features/files/presentation/markdown_view.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../support/app_harness.dart';

/// The platform's link actions, recorded.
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
  Future<void> shareFile(Uint8List bytes, {required String name, required String mime, Rect? origin}) async =>
      done.add(('share-file', '$name $mime ${bytes.length}'));
}

const _readme = '~/shop-api/README.md';
const _retry = '~/shop-api/src/payments/retry.py';

Future<(_Actions, GoRouter)> _open(WidgetTester tester, String path, {SbFlavor flavor = SbFlavor.mocha}) async {
  final actions = _Actions();
  await pumpDemoApp(tester, flavor: flavor, overrides: [linkActionsProvider.overrideWithValue(actions)]);
  final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
  router.go(Routes.fileView(path));
  await tester.pumpAndSettle();
  return (actions, router);
}

/// Lets the picture on screen decode (real async work), then settles.
Future<void> _decoded(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await tester.pumpAndSettle();
}

RenderImage _render(WidgetTester tester) => tester.renderObject<RenderImage>(
  find.descendant(of: find.byKey(const Key('image-picture')), matching: find.byType(RawImage)),
);

Future<void> _doubleTap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(at);
  await tester.pumpAndSettle();
}

String _title(WidgetTester tester) => tester
    .widget<Text>(find.descendant(of: find.byKey(const Key('viewer-title')), matching: find.byType(Text)).first)
    .data!;

void main() {
  group('markdown', () {
    testWidgets('a README draws as native blocks: headings, code with Copy, an alert, a table', (tester) async {
      await _open(tester, _readme);
      expect(find.byKey(const Key('markdown')), findsOneWidget);
      expect(find.byKey(const Key('md-code')), findsWidgets);
      expect(find.byKey(const Key('md-alert-note')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('md-table')),
        300,
        scrollable: find.descendant(of: find.byKey(const Key('markdown')), matching: find.byType(Scrollable)).first,
      );
      expect(find.byKey(const Key('md-table')), findsOneWidget);
    });

    testWidgets('a tap on a relative link pushes that file, and Back returns', (tester) async {
      await _open(tester, _readme);
      await tester.tapOnText(find.textRange.ofSubstring('architecture.md'));
      await tester.pumpAndSettle();
      expect(_title(tester), 'architecture.md');
      expect(find.byKey(const Key('md-mermaid')), findsOneWidget);
      await tester.tap(find.byKey(const Key('back')).last);
      await tester.pumpAndSettle();
      expect(_title(tester), 'README.md');
    });

    testWidgets('Copy on a code block copies its text', (tester) async {
      final (actions, _) = await _open(tester, _readme);
      await tester.tap(find.byKey(const Key('md-code-copy')).first);
      await tester.pump();
      expect(actions.done.single.$2, contains('uv sync'));
    });

    testWidgets('the source toggle shows the Markdown as code', (tester) async {
      await _open(tester, _readme);
      await tester.tap(find.byKey(const Key('viewer-source')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('markdown')), findsNothing);
      expect(find.byKey(const Key('code-lines')), findsOneWidget);
    });
  });

  group('code', () {
    testWidgets('a line range opens there, tinted', (tester) async {
      await _open(tester, '$_retry#L10-L12');
      expect(find.byKey(const Key('code-target')), findsOneWidget);
      expect(find.textContaining('def backoff', findRichText: true), findsOneWidget);
    });

    testWidgets('a wrapped line continues under its own indent, marked in the gutter', (tester) async {
      await _open(tester, _retry);
      // Line 11, the docstring: four spaces of indent, then text too long for a phone.
      final docstring = find.textContaining('Full jitter', findRichText: true);
      final indent = find.text('    ');
      expect(find.byKey(const Key('code-wrapped')), findsWidgets);
      expect(indent, findsWidgets);
      final textLeft = tester.getTopLeft(docstring).dx;
      final numbers = tester.getTopLeft(find.text('11')).dx;
      expect(textLeft, greaterThan(numbers + 40), reason: 'the text starts after the gutter and its indent');
      expect(tester.getSize(docstring).height, greaterThan(30), reason: 'it wraps onto a second row');
    });

    testWidgets('lines wrap on a phone; the toggle lets them scroll sideways', (tester) async {
      await _open(tester, _retry);
      expect(find.byKey(const Key('code-sideways')), findsNothing);
      await tester.tap(find.byKey(const Key('viewer-wrap')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('code-sideways')), findsWidgets);
    });
  });

  group('JSON', () {
    const json = '~/shop-api/openapi.json';
    final rows = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('json-row-'),
    );

    testWidgets('a tap on a closed object opens it, and its closing brace follows its children', (tester) async {
      await _open(tester, json);
      final before = rows.evaluate().length;
      await tester.tap(find.byKey(const Key('json-row-\$\u0000paths\u0000/orders')));
      await tester.pumpAndSettle();
      expect(rows.evaluate().length, greaterThan(before));
      expect(find.byKey(const Key('json-close-\$\u0000paths\u0000/orders')), findsOneWidget);
    });

    testWidgets('rows are compact: a one-line value is well under 48 high', (tester) async {
      await _open(tester, json);
      expect(tester.getSize(find.byKey(const Key('json-row-\$\u0000openapi'))).height, lessThan(40));
    });

    testWidgets('Expand all in the app bar opens every level, then offers Collapse all', (tester) async {
      await _open(tester, json);
      final before = rows.evaluate().length;
      await tester.tap(find.byKey(const Key('viewer-expand-all')));
      await tester.pumpAndSettle();
      expect(rows.evaluate().length, greaterThan(before));
      expect(find.byTooltip('Collapse all'), findsOneWidget);
      await tester.tap(find.byKey(const Key('viewer-expand-all')));
      await tester.pumpAndSettle();
      expect(rows.evaluate().length, before);
    });

    testWidgets('a long press on a row offers Copy path, which copies where the value is', (tester) async {
      final (actions, _) = await _open(tester, json);
      await tester.longPress(find.byKey(const Key('json-row-\$\u0000paths\u0000/orders')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('json-copy-path')));
      await tester.pumpAndSettle();
      expect(actions.done, [('copy', 'paths./orders')]);
    });
  });

  group('CSV', () {
    const csv = '~/shop-api/data/orders.csv';

    testWidgets('a row opens as a sheet of its fields', (tester) async {
      await _open(tester, csv);
      await tester.tap(find.byKey(const Key('table-row-2')));
      await tester.pumpAndSettle();
      final sheet = find.byKey(const Key('table-row-sheet'));
      expect(sheet, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.widgetWithText(SelectableText, 'o_1044')), findsOneWidget);
    });

    testWidgets('the subtitle counts the rows', (tester) async {
      await _open(tester, csv);
      expect(find.textContaining('6 rows'), findsOneWidget);
    });

    testWidgets('the first column stays while the others scroll; "more columns" goes once they are seen', (
      tester,
    ) async {
      await _open(tester, csv);
      expect(find.byKey(const Key('table-more-columns')), findsOneWidget);
      final left = tester.getTopLeft(find.text('o_1042')).dx;
      final created = tester.getTopLeft(find.text('created_at')).dx;
      await tester.drag(find.byKey(const Key('table-rows')), const Offset(-1000, 0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('o_1042')).dx, moreOrLessEquals(left));
      expect(tester.getTopLeft(find.text('created_at')).dx, lessThan(created));
      expect(find.byKey(const Key('table-more-columns')), findsNothing);
    });

    testWidgets('a pinch in makes the rows tighter', (tester) async {
      await _open(tester, csv);
      final row = find.byKey(const Key('table-row-0'));
      final before = tester.getSize(row).height;
      final center = tester.getCenter(find.byKey(const Key('table-rows')));
      final a = await tester.startGesture(center - const Offset(0, 100));
      final b = await tester.startGesture(center + const Offset(0, 100));
      await a.moveTo(center - const Offset(0, 30));
      await b.moveTo(center + const Offset(0, 30));
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(tester.getSize(row).height, lessThan(before));
    });
  });

  group('image', () {
    testWidgets('a small picture fits the screen, its pixels kept sharp; a double tap shows it at 1:1', (tester) async {
      await _open(tester, '~/shop-api/docs/img/backoff.png');
      await _decoded(tester);
      final picture = find.byKey(const Key('image-picture'));
      // 160 × 96 on a 390 px wide screen: fitted to its width, 2.4×.
      expect(tester.getSize(picture).width, moreOrLessEquals(390, epsilon: 0.5));
      expect(_render(tester).filterQuality, FilterQuality.none);
      await _doubleTap(tester, tester.getCenter(picture));
      expect(tester.getSize(picture), const Size(160, 96));
      expect(_render(tester).filterQuality, FilterQuality.high);
    });

    testWidgets('a small picture is enlarged at most 4×', (tester) async {
      await _open(tester, '~/shop-api/docs/img/backoff.png');
      tester.view
        ..physicalSize = const Size(1600, 1200)
        ..devicePixelRatio = 1;
      await _decoded(tester);
      expect(tester.getSize(find.byKey(const Key('image-picture'))), const Size(640, 384));
    });

    testWidgets('a large picture fits the screen, smoothed; a double tap zooms it to 1:1', (tester) async {
      await _open(tester, '~/shop-api/docs/img/sunset.png');
      await _decoded(tester);
      final picture = find.byKey(const Key('image-picture'));
      expect(tester.getSize(picture).width, moreOrLessEquals(390, epsilon: 0.5));
      expect(_render(tester).filterQuality, FilterQuality.medium);
      await _doubleTap(tester, tester.getCenter(picture));
      final viewer = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
      expect(viewer.transformationController!.value.getMaxScaleOnAxis(), moreOrLessEquals(960 / 390, epsilon: 0.01));
    });

    testWidgets('Info in the menu tells the dimensions, the size and when it changed', (tester) async {
      await _open(tester, '~/shop-api/docs/img/sunset.png');
      await _decoded(tester);
      await tester.tap(find.byKey(const Key('image-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('image-info')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('image-info-sheet')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('image-info-dimensions')), matching: find.text('960 × 640 px')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('image-info-size')), findsOneWidget);
      expect(find.byKey(const Key('image-info-modified')), findsOneWidget);
    });

    testWidgets('a picture tapped in Markdown opens full screen, swiping to the page\'s other pictures', (
      tester,
    ) async {
      await _open(tester, _readme);
      final image = find.byKey(const Key('md-image-docs/img/backoff.png'));
      await tester.scrollUntilVisible(image, 300, scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(image), alignment: 0.5);
      await _decoded(tester);
      await tester.tap(find.descendant(of: image, matching: find.byType(Image)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('image-viewer')), findsOneWidget);
      // The README's two pictures, not the folder's three.
      expect(find.text('1 of 2'), findsOneWidget);
      await tester.fling(find.byKey(const Key('image-pages')), const Offset(-300, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.text('jitter.png'), findsOneWidget);
    });

    test("a Markdown page's pictures of the box, in order, each once", () {
      final nodes = parseMarkdown(
        '![a](img/a.png) text ![w](https://x.dev/w.png)\n\n![b](/tmp/b.jpg)\n\n![a again](img/a.png) [doc](x.md)',
      );
      expect(markdownPictures(nodes, dir: '~/p'), ['~/p/img/a.png', '/tmp/b.jpg']);
    });

    for (final flavor in SbFlavor.values) {
      testWidgets('golden: a small picture fitted (${flavor.label})', (tester) async {
        await _open(tester, '~/shop-api/docs/img/backoff.png', flavor: flavor);
        await _decoded(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('../goldens/viewer_image.${flavor.name}.png'));
      });
    }

    testWidgets('a swipe goes to the next picture in the folder', (tester) async {
      await _open(tester, '~/shop-api/docs/img/backoff.png');
      expect(find.byKey(const Key('image-viewer')), findsOneWidget);
      await tester.fling(find.byKey(const Key('image-pages')), const Offset(-300, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.text('jitter.png'), findsOneWidget);
    });

    testWidgets('a drag down dismisses it back to the document', (tester) async {
      final (_, router) = await _open(tester, _readme);
      unawaited(router.push(Routes.fileView('~/shop-api/docs/img/backoff.png')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('image-viewer')), findsOneWidget);
      await tester.drag(find.byKey(const Key('image-dismiss')), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('image-viewer')), findsNothing);
      expect(_title(tester), 'README.md');
    });
  });

  testWidgets('a file the phone does not draw offers Open in…, which shares the file itself', (tester) async {
    final (actions, _) = await _open(tester, '/tmp/coverage/coverage.pdf');
    await tester.tap(find.byKey(const Key('viewer-open-in')));
    await tester.pumpAndSettle();
    expect(actions.done.single.$1, 'share-file');
    expect(actions.done.single.$2, startsWith('coverage.pdf application/pdf'));
  });

  testWidgets('a restricted file and a missing one are told apart', (tester) async {
    await _open(tester, '~/.ssh/id_ed25519');
    expect(find.byKey(const Key('viewer-problem-restricted')), findsOneWidget);
    expect(find.byKey(const Key('viewer-share')), findsNothing);
    await _open(tester, '~/shop-api/nope.md');
    expect(find.byKey(const Key('viewer-problem-notFound')), findsOneWidget);
  });

  testWidgets('a missing file opens the nearest folder that still exists', (tester) async {
    final (_, router) = await _open(tester, '~/shop-api/gone/deeper/nope.md');
    await tester.tap(find.byKey(const Key('viewer-open-folder')));
    await tester.pumpAndSettle();
    expect(router.state.uri.queryParameters['path'], '~/shop-api');
  });

  testWidgets('a missing file asks the sysop where it went, the question already written', (tester) async {
    await _open(tester, '~/shop-api/nope.md');
    await tester.tap(find.byKey(const Key('viewer-ask-sysop')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('link-tell-sheet')), findsOneWidget);
    expect(find.text('Where did ~/shop-api/nope.md go?'), findsOneWidget);
  });

  test('the folders above a path, nearest first', () {
    expect(parentsOf('~/a/b/c.md:12'), ['~/a/b', '~/a', '~']);
    expect(parentsOf('/tmp/x.log'), ['/tmp', '/']);
    expect(parentsOf('nope.md'), ['~']);
  });

  testWidgets('a tap on the title shows the full path, and Copy copies it', (tester) async {
    final (actions, _) = await _open(tester, _readme);
    await tester.tap(find.byKey(const Key('viewer-title')));
    await tester.pumpAndSettle();
    expect(find.text(_readme), findsWidgets);
    await tester.tap(find.byKey(const Key('viewer-copy-path')));
    await tester.pumpAndSettle();
    expect(actions.done, [('copy', _readme)]);
  });

  for (final flavor in SbFlavor.values) {
    testWidgets('golden: markdown (${flavor.label})', (tester) async {
      await _open(tester, '~/shop-api/docs/architecture.md', flavor: flavor);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../goldens/viewer_markdown.${flavor.name}.png'));
    });

    testWidgets('golden: JSON expanded (${flavor.label})', (tester) async {
      await _open(tester, '~/shop-api/openapi.json', flavor: flavor);
      await tester.tap(find.byKey(const Key('viewer-expand-all')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../goldens/viewer_json.${flavor.name}.png'));
    });

    testWidgets('golden: code at a range (${flavor.label})', (tester) async {
      await _open(tester, '$_retry#L10-L12', flavor: flavor);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../goldens/viewer_code.${flavor.name}.png'));
    });
  }
}
