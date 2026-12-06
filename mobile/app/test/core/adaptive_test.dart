import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/l10n/l10n.dart';
import 'package:swarmbox/core/platform/adaptive.dart';
import 'package:swarmbox/main.dart' show debugPlatform;
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// A bare app in Mocha with a button that runs [open] and keeps what it answered in [result].
Future<void> _pump(WidgetTester tester, Future<Object?> Function(BuildContext) open, List<Object?> result) async {
  tester.view
    ..physicalSize = const Size(390, 844) * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: SbTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      scrollBehavior: const SbScrollBehavior(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: const Key('open'),
              onPressed: () async => result.add(await open(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
}

Future<bool> _confirm(BuildContext context) => showConfirm(
  context,
  title: 'Forget it?',
  body: 'It cannot be undone.',
  confirmLabel: 'Forget',
  destructive: true,
  confirmKey: const Key('yes'),
  cancelKey: const Key('no'),
);

Widget _tall(BuildContext context, ScrollController? scroll) => ListView(
  key: const Key('sheet-list'),
  controller: scroll,
  children: [for (var i = 0; i < 40; i++) SizedBox(height: 48, child: Text('row $i'))],
);

double _sheetTop(WidgetTester tester) => tester.getTopLeft(find.byType(BottomSheet)).dy;

void main() {
  testWidgets('a confirm on iOS is a Cupertino alert, its confirm destructive', (tester) async {
    final result = <Object?>[];
    await _pump(tester, _confirm, result);
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.widget<CupertinoDialogAction>(find.byKey(const Key('yes'))).isDestructiveAction, isTrue);
    await tester.tap(find.byKey(const Key('yes')));
    await tester.pumpAndSettle();
    expect(result, [true]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a confirm on Android is a Material dialog; Cancel answers false', (tester) async {
    final result = <Object?>[];
    await _pump(tester, _confirm, result);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(CupertinoAlertDialog), findsNothing);
    await tester.tap(find.byKey(const Key('no')));
    await tester.pumpAndSettle();
    expect(result, [false]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('an action sheet answers the chosen value (${platform.name})', (tester) async {
      final result = <Object?>[];
      await _pump(
        tester,
        (context) => showActionSheet<String>(
          context,
          title: 'shop-api',
          actions: const [
            SbAction(label: 'Open', value: 'open', key: Key('a-open')),
            SbAction(label: 'Close', value: 'close', destructive: true, key: Key('a-close')),
          ],
        ),
        result,
      );
      expect(find.byType(CupertinoActionSheet), platform == TargetPlatform.iOS ? findsOneWidget : findsNothing);
      expect(find.byType(BottomSheet), platform == TargetPlatform.iOS ? findsNothing : findsOneWidget);
      await tester.tap(find.byKey(const Key('a-close')));
      await tester.pumpAndSettle();
      expect(result, ['close']);
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('a sheet with detents opens at the first, snaps up to the next, and closes below the first', (
    tester,
  ) async {
    final result = <Object?>[];
    await _pump(tester, (context) => showSbSheet<void>(context, detents: const [0.5, 1.0], builder: _tall), result);
    final half = _sheetTop(tester);
    expect(half, closeTo(844 / 2, 60));
    await tester.drag(find.byKey(const Key('sheet-handle')), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(_sheetTop(tester), lessThan(100), reason: 'snapped to the full detent');
    await tester.drag(find.byKey(const Key('sheet-handle')), const Offset(0, -10) + const Offset(0, 700));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(result, [null]);
  });

  testWidgets('a sheet swipes down to dismiss and the keyboard pushes its content up', (tester) async {
    final result = <Object?>[];
    await _pump(
      tester,
      (context) => showSbSheet<void>(context, builder: (_, _) => const SizedBox(key: Key('body'), height: 120)),
      result,
    );
    final bottom = tester.getBottomLeft(find.byKey(const Key('body'))).dy;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.byKey(const Key('body'))).dy, closeTo(bottom - 300, 1));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.fling(find.byKey(const Key('sheet-handle')), const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('the switch is the iOS switch on iOS', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SbTheme.dark(),
        home: Material(child: adaptiveSwitch(value: true, onChanged: (_) {})),
      ),
    );
    expect(find.byType(CupertinoSwitch), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('on iOS a pushed screen goes back with a swipe from the left edge', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SbTheme.dark(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('pushed')))),
            child: const Text('push'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('push'));
    await tester.pumpAndSettle();
    expect(find.text('pushed'), findsOneWidget);
    final edge = await tester.startGesture(const Offset(5, 300));
    for (var i = 0; i < 10; i++) {
      await edge.moveBy(const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await edge.up();
    await tester.pumpAndSettle();
    expect(find.text('pushed'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('the theme moves pages, scrolls and colours the system bars as each platform does', () {
    final theme = SbTheme.dark();
    expect(theme.pageTransitionsTheme.builders[TargetPlatform.iOS], isA<CupertinoPageTransitionsBuilder>());
    expect(theme.pageTransitionsTheme.builders[TargetPlatform.android], isA<PredictiveBackPageTransitionsBuilder>());
    expect(SbScrollBehavior.physicsFor(TargetPlatform.iOS), isA<BouncingScrollPhysics>());
    expect(SbScrollBehavior.physicsFor(TargetPlatform.android), isA<ClampingScrollPhysics>());
    expect(SbFlavor.mocha.systemOverlayStyle.statusBarIconBrightness, Brightness.light);
    expect(SbFlavor.latte.systemOverlayStyle.statusBarIconBrightness, Brightness.dark);
  });

  test('?platform= picks the look on the web', () {
    expect(debugPlatform({'platform': 'ios'}), TargetPlatform.iOS);
    expect(debugPlatform({'platform': 'android'}), TargetPlatform.android);
    expect(debugPlatform({'platform': 'beos'}), isNull);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('a menu checks only the chosen item of a set (${platform.name})', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SbTheme.dark(),
          home: Scaffold(
            body: Center(
              child: AdaptiveMenuButton(
                label: 'View',
                buttonKey: const Key('menu'),
                items: [
                  SbMenuItem(key: const Key('a'), label: 'Name', checked: true, onSelected: () {}),
                  SbMenuItem(key: const Key('b'), label: 'Date', checked: false, onSelected: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('menu')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byKey(const Key('a')), matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget,
      );
      expect(find.descendant(of: find.byKey(const Key('b')), matching: find.byIcon(Icons.check_rounded)), findsNothing);
    }, variant: TargetPlatformVariant.only(platform));
  }

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('a menu button in a header that answers a long press is its own labelled button (${platform.name})', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: SbTheme.dark(),
          home: Scaffold(
            body: GestureDetector(
              onLongPress: () {},
              child: Row(
                children: [
                  const Expanded(child: Text('Sysop')),
                  AdaptiveMenuButton(
                    label: 'More',
                    identifier: 'chat.more',
                    buttonKey: const Key('menu'),
                    items: [SbMenuItem(label: 'New conversation', onSelected: () {})],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      // One node: the identifier, the label and the button on the same one, never a container around the button.
      final node = tester.getSemantics(find.bySemanticsIdentifier('chat.more'));
      expect(node, isSemantics(label: 'More', isButton: true));
      expect(find.bySemanticsLabel('More'), findsOneWidget);
      semantics.dispose();
    }, variant: TargetPlatformVariant.only(platform));
  }
}
