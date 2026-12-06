import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/features/settings/application/box_settings.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

class _Actions extends LinkActions {
  final done = <(String, String)>[];

  @override
  Future<bool> openInApp(String url) async {
    done.add(('in-app', url));
    return true;
  }

  @override
  Future<void> copy(String text) async => done.add(('copy', text));
}

/// The demo box refusing every change, as a box does when this device may not.
class _RefusingDemo extends DemoLink {
  _RefusingDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  Future<BoxSettings> updateBoxSettings(UpdateBoxSettingsRequest request) async =>
      throw const LinkRefusal('read_only', 'not from here');
}

/// The demo box before 1.12: no box settings.
class _OlderDemo extends DemoLink {
  _OlderDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  Set<String> get capabilities => super.capabilities.difference({BoxCapability.boxSettings});
}

Future<DemoLink> _open(WidgetTester tester, String path, {DemoLink? link, _Actions? actions, String? studio}) async {
  final demo = await pumpDemoApp(
    tester,
    link: link,
    overrides: [
      if (actions != null) linkActionsProvider.overrideWithValue(actions),
      if (studio != null) studioUrlProvider.overrideWithValue(studio),
    ],
  );
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);
  await tester.pumpAndSettle();
  return demo;
}

/// Scrolls the list until [target] is built and on screen (the hub's list builds its rows as they come in).
Future<void> _reach(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 200, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(target);
}

/// Whether [key] is ever built while the list is scrolled from top to bottom.
Future<bool> _anywhere(WidgetTester tester, String key) async {
  final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
  while (true) {
    if (find.byKey(Key(key)).evaluate().isNotEmpty) return true;
    if (position.pixels >= position.maxScrollExtent) return false;
    position.jumpTo((position.pixels + 300).clamp(0, position.maxScrollExtent));
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  await _reach(tester, target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

bool _checked(WidgetTester tester, String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byIcon(Icons.check_rounded)).evaluate().isNotEmpty;

void main() {
  group('Box hub › Box settings', () {
    testWidgets('each setting pushes its list, the box\'s choice checked', (tester) async {
      await _open(tester, Routes.box);
      await _reach(tester, find.byKey(const Key('box-settings')));
      expect(find.byKey(const Key('box-settings')), findsOneWidget);
      await _tap(tester, 'box-setting-newSessions');
      expect(find.byKey(const Key('box-setting-list-newSessions')), findsOneWidget);
      expect(_checked(tester, 'box-choice-newSessions-worktree'), isTrue);
    });

    testWidgets('a choice is applied on the box and the check moves', (tester) async {
      final link = await _open(tester, Routes.boxSetting('defaultAgent'));
      await _tap(tester, 'box-choice-defaultAgent-codex');
      expect(link.box.boxSettings().defaultAgent, 'codex');
      expect(_checked(tester, 'box-choice-defaultAgent-codex'), isTrue);
      expect(_checked(tester, 'box-choice-defaultAgent-claude'), isFalse);
    });

    testWidgets('a language choice reaches the box as its wire value', (tester) async {
      final link = await _open(tester, Routes.boxSetting('agentLanguage'));
      await _tap(tester, 'box-choice-agentLanguage-portuguese');
      expect(link.box.boxSettings().agentLanguage, UiLanguage.ptBr);
    });

    testWidgets('a refusal from the box is said, and the check stays', (tester) async {
      await _open(tester, Routes.boxSetting('newSessions'), link: _RefusingDemo());
      await _tap(tester, 'box-choice-newSessions-sameFolder');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(_checked(tester, 'box-choice-newSessions-worktree'), isTrue);
    });

    testWidgets('a long press on the commit copies it whole', (tester) async {
      final actions = _Actions();
      await _open(tester, Routes.box, actions: actions);
      final commit = find.byKey(const Key('box-fact-commit'));
      await _reach(tester, commit);
      await tester.pumpAndSettle();
      await tester.longPress(commit);
      await tester.pumpAndSettle();
      expect(actions.done, [('copy', '8fbdc20d5374a1c2e3f4b5a6978877665544332')]);
    });

    testWidgets('the demo box has no Studio row', (tester) async {
      await _open(tester, Routes.box);
      expect(await _anywhere(tester, 'box-more-in-studio'), isFalse);
    });

    testWidgets('a paired box without box.admin opens its Studio in the browser view inside the app', (tester) async {
      final actions = _Actions();
      await _open(tester, Routes.box, actions: actions, studio: 'https://devbox.example.dev/');
      await _tap(tester, 'box-more-in-studio');
      expect(actions.done, [('in-app', 'https://devbox.example.dev/')]);
    });

    testWidgets('a box before 1.12 shows no section', (tester) async {
      await _open(tester, Routes.box, link: _OlderDemo());
      expect(await _anywhere(tester, 'box-settings'), isFalse);
    });
  });
}
