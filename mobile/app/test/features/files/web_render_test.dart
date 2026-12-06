import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/features/files/application/web_render.dart';
import 'package:swarmbox/features/files/domain/web_render_page.dart';
import 'package:swarmbox/features/files/presentation/web_surface.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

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
  Future<void> shareFile(Uint8List bytes, {required String name, required String mime, Rect? origin}) async =>
      done.add(('share-file', '$name $mime ${bytes.length}'));
}

/// The WebView, stood in for: what it was given, and the page's answers played back.
class _Surfaces {
  final specs = <WebSurfaceSpec>[];

  WebSurfaceSpec get last => specs.last;

  Widget build(WebSurfaceSpec spec) {
    specs.add(spec);
    spec.port.attach((m) {
      // A drawn diagram exported: a PNG's first bytes.
      if (m == 'export') spec.onMessage('{"type":"image","data":"iVBORw0KGgo="}');
    });
    return const SizedBox.expand(key: Key('fake-surface'));
  }
}

const _architecture = '~/shop-api/docs/architecture.md';
const _coverage = '/tmp/coverage/index.html';

Future<(_Actions, _Surfaces, GoRouter)> _open(WidgetTester tester, String path) async {
  final actions = _Actions();
  final surfaces = _Surfaces();
  await pumpDemoApp(
    tester,
    overrides: [
      linkActionsProvider.overrideWithValue(actions),
      webSurfaceProvider.overrideWithValue(surfaces.build),
      mermaidScriptProvider.overrideWith((ref) async => 'window.mermaid = {};'),
    ],
  );
  final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
  router.go(Routes.fileView(path));
  await tester.pumpAndSettle();
  return (actions, surfaces, router);
}

/// A few frames: the diagram's spinner turns until the page says it is drawn.
Future<void> _drawing(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _drawn(WidgetTester tester, _Surfaces surfaces) async {
  surfaces.last.onMessage('{"type":"size","width":240,"height":320}');
  await tester.pumpAndSettle();
}

void main() {
  group('a Mermaid block', () {
    testWidgets('shows its source and Show diagram; the diagram is drawn only once asked', (tester) async {
      final (_, surfaces, _) = await _open(tester, _architecture);
      expect(find.byKey(const Key('mermaid-code')), findsOneWidget);
      expect(find.byKey(const Key('web-render')), findsNothing);
      expect(surfaces.specs, isEmpty);

      await tester.tap(find.byKey(const Key('mermaid-show')));
      await _drawing(tester);
      expect(find.byKey(const Key('web-render')), findsOneWidget);
      expect(find.byKey(const Key('mermaid-code')), findsNothing);
      expect(surfaces.last.page, contains('stateDiagram-v2'));
      expect(surfaces.last.interactive, isFalse);
    });

    testWidgets('Show source goes back to the code', (tester) async {
      final (_, surfaces, _) = await _open(tester, _architecture);
      await tester.tap(find.byKey(const Key('mermaid-show')));
      await _drawing(tester);
      await _drawn(tester, surfaces);
      await tester.tap(find.byKey(const Key('mermaid-source')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mermaid-code')), findsOneWidget);
      expect(find.byKey(const Key('web-render')), findsNothing);
    });

    testWidgets('a diagram Mermaid cannot draw keeps its source, with the reason', (tester) async {
      final (_, surfaces, _) = await _open(tester, _architecture);
      await tester.tap(find.byKey(const Key('mermaid-show')));
      await _drawing(tester);
      surfaces.last.onMessage('{"type":"error","message":"Parse error on line 2"}');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mermaid-error')), findsOneWidget);
      expect(find.byKey(const Key('mermaid-code')), findsOneWidget);
    });

    testWidgets('Share as image shares the drawn diagram as a PNG', (tester) async {
      final (actions, surfaces, _) = await _open(tester, _architecture);
      await tester.tap(find.byKey(const Key('mermaid-show')));
      await _drawing(tester);
      await _drawn(tester, surfaces);
      await tester.tap(find.byKey(const Key('mermaid-share')));
      await tester.pumpAndSettle();
      expect(actions.done.single.$1, 'share-file');
      expect(actions.done.single.$2, startsWith('diagram.png image/png'));
    });

    testWidgets('Full screen pushes the diagram, taking the touches, and Back returns', (tester) async {
      final (_, surfaces, _) = await _open(tester, _architecture);
      await tester.tap(find.byKey(const Key('mermaid-show')));
      await _drawing(tester);
      await _drawn(tester, surfaces);
      await tester.tap(find.byKey(const Key('mermaid-full')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('diagram-screen')), findsOneWidget);
      expect(surfaces.specs.where((s) => s.interactive), isNotEmpty);
      await tester.tap(find.byKey(const Key('back')).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('diagram-screen')), findsNothing);
      expect(find.byKey(const Key('md-mermaid')), findsOneWidget);
    });
  });

  group('an .html file', () {
    testWidgets('opens as its page, in the sandbox, and View source toggles to its code', (tester) async {
      final (_, surfaces, _) = await _open(tester, _coverage);
      expect(find.byKey(const Key('web-render')), findsOneWidget);
      expect(surfaces.last.page, contains('allow-scripts'));
      expect(surfaces.last.interactive, isTrue);

      await tester.tap(find.byKey(const Key('viewer-source')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('web-render')), findsNothing);
      expect(find.byKey(const Key('code-lines')), findsOneWidget);

      await tester.tap(find.byKey(const Key('viewer-source')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('web-render')), findsOneWidget);
    });

    testWidgets('a link of the page opens as the app opens links', (tester) async {
      final (actions, surfaces, router) = await _open(tester, _coverage);
      surfaces.last.onMessage('{"type":"link","href":"https://example.com/report"}');
      await tester.pumpAndSettle();
      expect(actions.done.single, ('in-app', 'https://example.com/report'));

      surfaces.last.onMessage('{"type":"link","href":"~/shop-api/README.md"}');
      await tester.pumpAndSettle();
      expect(router.state.uri.queryParameters['path'], '~/shop-api/README.md');
    });
  });

  group('the page', () {
    const theme = (
      dark: true,
      background: '#11111b',
      surface: '#1e1e2e',
      text: '#cdd6f4',
      muted: '#a6adc8',
      accent: '#cba6f7',
      line: '#45475a',
    );

    test('fetches nothing: its policy has no source but itself', () {
      final page = webRenderPage(kind: WebRenderKind.mermaid, source: 'graph TD; a-->b', theme: theme, mermaidJs: '1');
      expect(page, contains(webRenderPolicy));
      expect(webRenderPolicy, contains("default-src 'none'"));
      expect(webRenderPolicy, isNot(contains('http')));
    });

    test('a source cannot close its script', () {
      final page = webRenderPage(kind: WebRenderKind.html, source: '<script>x()</script><b>hi</b>', theme: theme);
      final config = page.substring(page.indexOf('SB_CONFIG'));
      expect(config.substring(0, config.indexOf('</script>')), isNot(contains('</')));
    });

    test('the bundled Mermaid goes in whole, only a closing script tag escaped', () {
      final page = webRenderPage(
        kind: WebRenderKind.mermaid,
        source: 'graph TD',
        theme: theme,
        mermaidJs: r'var r=/<\//g; var s="</SCRIPT>";',
      );
      expect(page, contains(r'var r=/<\//g; var s="<\/SCRIPT>";'));
    });
  });
}
