import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/sysop_activity/application/sysop_activity_provider.dart';
import 'package:swarmbox/features/sysop_activity/data/activity_source.dart';
import 'package:swarmbox/features/sysop_activity/domain/sysop_activity.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../support/app_harness.dart';

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Future<void> _pump(WidgetTester tester, [Duration total = const Duration(milliseconds: 800)]) async {
  for (var t = Duration.zero; t < total; t += const Duration(milliseconds: 100)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _go(WidgetTester tester, String path) async {
  _container(tester).read(routerProvider).go(path);
  await _pump(tester);
}

/// [text] somewhere in the row of [key].
Finder _inRow(String key, String text) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.textContaining(text));

Future<void> _scrollTo(WidgetTester tester, String key) =>
    tester.scrollUntilVisible(find.byKey(Key(key)), 200, scrollable: find.byType(Scrollable).last);

SysopEvent _event(String id, String repo, {SysopEventKind kind = SysopEventKind.notify}) =>
    SysopEvent(id: id, kind: kind, at: designMoment, text: 'about $repo', repo: repo);

void main() {
  group('the conversation', () {
    testWidgets('switches to Activity with its segmented control, and back to the dock', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopChat);
      expect(find.byKey(const Key('sysop-chat-view')), findsOneWidget);
      expect(find.byKey(const Key('sysop-activity')), findsNothing);

      await tester.tap(find.byKey(const Key('segment-Activity')));
      await _pump(tester);
      expect(find.byKey(const Key('sysop-activity')), findsOneWidget);
      expect(find.byKey(const Key('automation-a1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('segment-Conversation')));
      await _pump(tester);
      expect(find.byKey(const Key('sysop-activity')), findsNothing);
    });

    testWidgets('a link to the Activity view while the conversation shows switches to it', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopChat);
      await _go(tester, Routes.sysopActivity);
      expect(find.byKey(const Key('sysop-activity')), findsOneWidget);
    });

    testWidgets('a box that does not serve the activity shows no segmented control', (tester) async {
      await pumpDemoApp(tester, overrides: [sysopActivityServedProvider.overrideWithValue(false)]);
      await _go(tester, Routes.sysopActivity);
      expect(find.byKey(const Key('sysop-chat-view')), findsNothing);
      expect(find.byKey(const Key('sysop-activity')), findsNothing);
    });
  });

  group('automations', () {
    testWidgets('the sheet pauses an active one, and resumes it', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopActivity);
      expect(_inRow('automation-a1', 'next in'), findsOne);

      await tester.tap(find.byKey(const Key('automation-a1')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('automation-sheet-pause')));
      await _pump(tester);
      expect(_inRow('automation-a1', 'paused'), findsOne);

      await tester.longPress(find.byKey(const Key('automation-a1')));
      await _pump(tester);
      expect(find.byKey(const Key('automation-sheet-pause')), findsNothing);
      await tester.tap(find.byKey(const Key('automation-sheet-resume')));
      await _pump(tester);
      expect(_inRow('automation-a1', 'next in'), findsOne);
    });

    testWidgets('End asks a destructive confirm: Cancel keeps it, End ends it and its actions go', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopActivity);

      await tester.tap(find.byKey(const Key('automation-a2')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('automation-sheet-cancel')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('automation-cancel-keep')));
      await _pump(tester);
      expect(_inRow('automation-a2', 'paused'), findsOne);

      await tester.tap(find.byKey(const Key('automation-a2')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('automation-sheet-cancel')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('automation-cancel-confirm')));
      await _pump(tester);
      expect(_inRow('automation-a2', 'ended'), findsOne);

      await tester.tap(find.byKey(const Key('automation-a2')));
      await _pump(tester);
      expect(find.byKey(const Key('automation-sheet-cancel')), findsNothing, reason: 'an ended one offers nothing');
    });

    testWidgets('a row says its name, what it does, its run limit, failed runs and who paused it (1.17)', (
      tester,
    ) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopActivity);
      expect(_inRow('automation-a1', 'Test watch'), findsOne);
      expect(_inRow('automation-a1', 'Runs the fast tests in shop-api'), findsOne);
      expect(_inRow('automation-a1', 'run 6 of 12 · 2 failed'), findsOne);
      expect(_inRow('automation-a2', 'paused: the sysop is out of quota'), findsOne);
    });

    testWidgets('the sheet keeps the sysop\'s instructions behind Instructions', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopActivity);
      await tester.tap(find.byKey(const Key('automation-a1')));
      await _pump(tester);
      expect(find.textContaining('Run the fast test suite'), findsNothing);
      await tester.tap(find.byKey(const Key('automation-sheet-instructions')));
      await _pump(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('automation-instructions')),
          matching: find.textContaining('Run the fast test suite'),
        ),
        findsOne,
      );
    });

    testWidgets('an End can be undone from its snack bar: the schedule comes back as it was', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopActivity);
      await tester.tap(find.byKey(const Key('automation-a1')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('automation-sheet-cancel')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('automation-cancel-confirm')));
      await _pump(tester);
      expect(_inRow('automation-a1', 'ended'), findsOne);
      await tester.tap(find.byKey(const Key('automation-undo')));
      await _pump(tester);
      expect(_inRow('automation-a1', 'next in'), findsOne);
    });

    testWidgets('swiping from the start edge uncovers Pause', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopActivity);
      await tester.drag(find.byKey(const Key('automation-a1')), const Offset(120, 0));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('automation-pause-a1')));
      await _pump(tester);
      expect(_inRow('automation-a1', 'paused'), findsOne);
    });
  });

  group('notes', () {
    testWidgets('Delete asks first; confirmed, the note goes', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.sysopActivity);
      await _scrollTo(tester, 'note-style');

      await tester.tap(find.byKey(const Key('note-style')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('note-sheet-delete')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('note-delete-keep')));
      await _pump(tester);
      expect(find.byKey(const Key('note-style')), findsOneWidget);

      await tester.tap(find.byKey(const Key('note-style')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('note-sheet-delete')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('note-delete-confirm')));
      await _pump(tester);
      expect(find.byKey(const Key('note-style')), findsNothing);
      expect(find.text('Forgot style'), findsOneWidget);
    });
  });

  group('events', () {
    testWidgets('the repository chips filter them', (tester) async {
      final activity = SysopActivity(
        events: [_event('e1', 'shop-api'), _event('e2', 'docs'), _event('e3', 'shop-api')],
        automations: const [],
        notes: const [],
      );
      await pumpDemoApp(tester, overrides: [sysopActivityProvider.overrideWith((ref) async => activity)]);
      await _go(tester, Routes.sysopActivity);
      await _scrollTo(tester, 'events-repo-docs');
      expect(find.byKey(const Key('event-e2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('events-repo-docs')));
      await _pump(tester);
      expect(find.byKey(const Key('event-e1')), findsNothing);
      expect(find.byKey(const Key('event-e2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('events-repo-all')));
      await _pump(tester);
      expect(find.byKey(const Key('event-e1')), findsOneWidget);
    });
  });

  group('the box\'s lists', () {
    test('events come newest first; a kind or state this app does not know is other, or left out', () {
      final box = FakeBox.design(clock: () => designMoment);
      final events = box.sysopEvents();
      final unknown = events.copyWith(
        events: [
          ...events.events,
          events.events.last.copyWith(id: 'new', kind: wire.SysopEventKind.unknown),
        ],
      );
      final autos = box.automations();
      final odd = autos.copyWith(
        automations: [
          ...autos.automations,
          autos.automations.first.copyWith(id: 'a9', state: wire.AutomationState.unknown),
        ],
      );
      final a = activityOf(unknown, odd, box.sysopNotes());
      expect(a.events.first.id, 'new');
      expect(a.events.first.kind, SysopEventKind.other);
      expect(a.events.map((e) => e.at).toList(), [...a.events.map((e) => e.at)]..sort((x, y) => y.compareTo(x)));
      expect(a.automations.map((x) => x.id), ['a1', 'a2']);
      expect(a.repos, ['shop-api']);
    });

    test('an automation offers pause or resume, and end, until it ended', () {
      Automation of(AutomationState s) =>
          Automation(id: 'a1', kind: AutomationKind.schedule, state: s, description: 'd', prompt: 'p', runs: 0);
      expect(of(AutomationState.active).actions, [AutomationAction.pause, AutomationAction.cancel]);
      expect(of(AutomationState.paused).actions, [AutomationAction.resume, AutomationAction.cancel]);
      expect(of(AutomationState.ended).actions, isEmpty);
    });
  });
}
