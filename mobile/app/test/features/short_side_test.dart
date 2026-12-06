import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/onboarding/domain/onboarding.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

/// The phone's short side (M84): home on its side shows an agent under a one-line sysop, and the terminal starts its
/// lines at its top with the scrollback a flick away.
void _window(WidgetTester tester, double w, double h) {
  tester.view
    ..physicalSize = Size(w, h) * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> _terminal(WidgetTester tester, List<String> lines) async {
  final link = TestLink()..screenAs = (lines, null);
  await pumpDemoApp(tester, link: link);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.terminal('t5'));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 800)); // the terminal's first size, told and settled
  await tester.pumpAndSettle();
}

final _well = find.byKey(const Key('lens-screen-well'));
final _text = find.byKey(const Key('lens-screen-text'));
final _jump = find.byKey(const Key('terminal-jump-live'));

double _jumpOpacity(WidgetTester tester) =>
    tester.widget<AnimatedOpacity>(find.ancestor(of: _jump, matching: find.byType(AnimatedOpacity)).first).opacity;

void main() {
  group('home on a phone on its side', () {
    testWidgets('the sysop is one line, the tip waits, and the first agent card is on screen', (tester) async {
      await pumpDemoApp(tester, onboarding: const OnboardingState(loaded: true, welcomeSeen: true)); // the tip due
      _window(tester, 844, 390);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sysop-line')), findsOneWidget);
      expect(find.byKey(const Key('tip-holdToPoint')), findsNothing);
      final list = tester.getRect(find.byKey(const Key('home-list')));
      final card = tester.getRect(find.byKey(const Key('home-agent-t1')));
      expect(card.top, lessThan(list.bottom - 48), reason: 'the first agent shows, not only the sysop and a header');
    });

    testWidgets('the line\'s chevron opens the whole card in place, and its own folds it back', (tester) async {
      await pumpDemoApp(tester);
      _window(tester, 844, 390);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sysop-card-expand')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sysop-line')), findsNothing);
      expect(find.byKey(const Key('sysop-card-watching')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sysop-card-collapse')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sysop-line')), findsOneWidget);
    });

    testWidgets('a tap on the line opens the conversation, as the card does', (tester) async {
      await pumpDemoApp(tester);
      _window(tester, 844, 390);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sysop-pinned-card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('conversation')), findsOneWidget);
    });
  });

  group('the terminal', () {
    testWidgets('a few lines start at the screen\'s top, not at its foot', (tester) async {
      await _terminal(tester, ['> hello', 'world']);
      expect(tester.getTopLeft(_text).dy - tester.getTopLeft(_well).dy, lessThan(24));
    });

    testWidgets('scrolled back into the history, a pill brings the newest lines back', (tester) async {
      await _terminal(tester, [for (var i = 0; i < 200; i++) 'line $i']);
      expect(_jumpOpacity(tester), 0);
      await tester.drag(find.byKey(const Key('terminal-scroll')), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(_jumpOpacity(tester), 1);
      await tester.tap(_jump);
      await tester.pumpAndSettle();
      expect(_jumpOpacity(tester), 0);
      final scroll = tester.widget<SingleChildScrollView>(find.byKey(const Key('terminal-scroll')));
      expect(scroll.controller!.offset, 0);
    });
  });
}
