import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/sysop/presentation/sysop_dock.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';

/// List and detail on an expanded screen (M29): home stays on the left, what it opens shows on the right.
void _size(WidgetTester tester, Size logical) {
  tester.view
    ..physicalSize = logical * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

GoRouter _router(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);

const _tablet = Size(1024, 768);
final _list = find.byKey(const Key('home-list'));
final _empty = find.byKey(const Key('two-pane-empty'));
final _lens = find.byKey(const Key('lens-title'));

bool _selected(WidgetTester tester, String key) =>
    isSemantics(isSelected: true).matches(tester.getSemantics(find.byKey(Key(key))), <dynamic, dynamic>{});

Future<void> _tablet2(WidgetTester tester) async {
  await pumpDemoApp(tester);
  _size(tester, _tablet);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('on a tablet, home shows beside an empty detail', (tester) async {
    await _tablet2(tester);
    expect(_list, findsOneWidget);
    expect(_empty, findsOneWidget);
    expect(tester.getTopLeft(_empty).dx, greaterThanOrEqualTo(380));
  });

  testWidgets('a tap on an agent opens its Lens on the right, the list stays and highlights it', (tester) async {
    await _tablet2(tester);
    await tester.tap(find.byKey(const Key('home-agent-t1')));
    await tester.pumpAndSettle();
    expect(_lens, findsOneWidget);
    expect(_list, findsOneWidget);
    expect(tester.getTopLeft(_lens).dx, greaterThan(380));
    expect(_selected(tester, 'home-agent-t1'), isTrue);
    expect(_selected(tester, 'home-agent-t2'), isFalse);
  });

  testWidgets('another pick replaces the detail, and Back returns to the empty detail', (tester) async {
    await _tablet2(tester);
    await tester.tap(find.byKey(const Key('home-agent-t1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-agent-t2')));
    await tester.pumpAndSettle();
    expect(_router(tester).state.uri.path, Routes.lens('t2'));
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(_empty, findsOneWidget);
    expect(_list, findsOneWidget);
  });

  testWidgets('a screen opened from the detail is pushed on the right, and Back returns to it', (tester) async {
    await _tablet2(tester);
    await tester.tap(find.byKey(const Key('home-agent-t1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-agent-terminal')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
    expect(_selected(tester, 'home-agent-t1'), isTrue);
    await tester.tap(find.byKey(const Key('back')).last);
    await tester.pumpAndSettle();
    expect(_lens, findsOneWidget);
  });

  testWidgets('with the conversation on the right, its dock is the only one', (tester) async {
    await _tablet2(tester);
    expect(find.byType(SysopDock), findsOneWidget); // home's
    await tester.tap(find.byKey(const Key('sysop-pinned-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sysop-chat-header')), findsOneWidget);
    expect(find.byType(SysopDock), findsOneWidget);
    expect(_selected(tester, 'sysop-pinned-card'), isTrue);
  });

  testWidgets('a deep link opens in the pane beside the list', (tester) async {
    await _tablet2(tester);
    _router(tester).go(Routes.settings);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('to-connection')), findsOneWidget);
    expect(_list, findsOneWidget);
  });

  testWidgets('turning the tablet keeps the selection and the list as it was', (tester) async {
    await _tablet2(tester);
    await tester.tap(find.byKey(const Key('fold-shop-api')));
    await tester.tap(find.byKey(const Key('sysop-pinned-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-agent-t1')), findsNothing); // shop-api folded
    final chat = find.byKey(const Key('sysop-chat-header'));
    expect(chat, findsOneWidget);

    _size(tester, const Size(768, 1024)); // portrait: too narrow for two
    await tester.pumpAndSettle();
    expect(chat, findsOneWidget);
    expect(_list, findsNothing);

    _size(tester, _tablet);
    await tester.pumpAndSettle();
    expect(chat, findsOneWidget);
    expect(_selected(tester, 'sysop-pinned-card'), isTrue);
    expect(find.byKey(const Key('home-agent-t1')), findsNothing); // still folded
  });

  for (final (name, size) in [('phone', Size(390, 844)), ('phone on its side', Size(844, 390))]) {
    testWidgets('on a $name nothing changes: the Lens is pushed over home', (tester) async {
      await pumpDemoApp(tester);
      _size(tester, size);
      await tester.pumpAndSettle();
      expect(_empty, findsNothing);
      await tester.ensureVisible(find.byKey(const Key('home-agent-t1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-agent-t1')));
      await tester.pumpAndSettle();
      expect(_lens, findsOneWidget);
      expect(_list, findsNothing);
      await tester.tap(find.byKey(const Key('back')));
      await tester.pumpAndSettle();
      expect(_list, findsOneWidget);
    });
  }
}
