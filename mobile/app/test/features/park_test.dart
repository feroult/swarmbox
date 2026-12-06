import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

const _pin = 'p_5f3a90'; // the design box's parked "Release 0.1.4"

Agent? _agent(TestLink link, String id) => link.snapshot.agents.where((a) => a.agentId == id).firstOrNull;
Parked? _parked(TestLink link, String pin) => link.snapshot.parked.where((p) => p.pinId == pin).firstOrNull;

Future<TestLink> _home(WidgetTester tester, {bool park = true}) async {
  final box = FakeBox.design(clock: () => designMoment);
  final link = TestLink(box: box, only: park ? null : box.meta.capabilities.difference({'agents.park'}));
  await pumpDemoApp(tester, link: link);
  return link;
}

Future<void> _swipe(WidgetTester tester, Finder row, double dx) async {
  await _show(tester, row);
  await tester.drag(row, Offset(dx, 0));
  await tester.pumpAndSettle();
}

/// Scrolls the home list until [row] is in view.
Future<void> _show(WidgetTester tester, Finder row) async {
  await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}

/// Opens Shells · Parked and brings the parked row into view.
Future<Finder> _parkedRow(WidgetTester tester) async {
  await tester.drag(find.byKey(const Key('home-list')), const Offset(0, -400));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('toggle-shells')));
  await tester.pumpAndSettle();
  final row = find.byKey(const Key('home-parked-$_pin'));
  await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  return row;
}

void main() {
  group('Park on an agent card', () {
    testWidgets('the trailing swipe offers Park between Interrupt and Close', (tester) async {
      await _home(tester);
      await _swipe(tester, find.byKey(const Key('home-agent-t2')), -200);
      final x = [
        for (final k in ['interrupt', 'park', 'close']) tester.getCenter(find.byKey(Key('swipe-$k-t2'))).dx,
      ];
      expect(x, orderedEquals([...x]..sort()));
    });

    testWidgets('an idle agent parks at once, and Undo wakes it again', (tester) async {
      final link = await _home(tester);
      expect(_agent(link, 't3')!.state, isNot(AgentState.working));
      await _swipe(tester, find.byKey(const Key('home-agent-t3')), -200);
      await tester.tap(find.byKey(const Key('swipe-park-t3')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('agent-park-confirm')), findsNothing);
      expect(_agent(link, 't3'), isNull);
      expect(link.snapshot.parked.map((p) => p.title), contains('App Flutter UX'));
      await tester.tap(find.byKey(const Key('agent-park-undo')));
      await tester.pumpAndSettle();
      expect(link.snapshot.parked.map((p) => p.title), isNot(contains('App Flutter UX')));
      expect(link.snapshot.agents.map((a) => a.title), contains('App Flutter UX'));
    });

    testWidgets('a working agent asks first; Cancel keeps it working', (tester) async {
      final link = await _home(tester);
      expect(_agent(link, 't1')!.state, AgentState.working);
      await _swipe(tester, find.byKey(const Key('home-agent-t1')), -200);
      await tester.tap(find.byKey(const Key('swipe-park-t1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('agent-park-confirm')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(_agent(link, 't1'), isNotNull);
      await _swipe(tester, find.byKey(const Key('home-agent-t1')), -200);
      await tester.tap(find.byKey(const Key('swipe-park-t1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('agent-park-yes')));
      await tester.pumpAndSettle();
      expect(_agent(link, 't1'), isNull);
      expect(find.byKey(const Key('agent-park-undo')), findsNothing, reason: 'waking does not bring its task back');
    });

    testWidgets('the context sheet offers Park, before Close', (tester) async {
      final link = await _home(tester);
      await _show(tester, find.byKey(const Key('home-agent-t3')));
      await tester.longPress(find.byKey(const Key('home-agent-t3')));
      await tester.pumpAndSettle();
      final park = tester.getTopLeft(find.byKey(const Key('agent-action-park'))).dy;
      expect(park, lessThan(tester.getTopLeft(find.byKey(const Key('agent-action-close'))).dy));
      await tester.tap(find.byKey(const Key('agent-action-park')));
      await tester.pumpAndSettle();
      expect(_agent(link, 't3'), isNull);
    });

    testWidgets('a box that cannot park on request offers no Park', (tester) async {
      await _home(tester, park: false);
      await _swipe(tester, find.byKey(const Key('home-agent-t2')), -200);
      expect(find.byKey(const Key('swipe-close-t2')), findsOneWidget);
      expect(find.byKey(const Key('swipe-park-t2')), findsNothing);
    });
  });

  group('a parked row', () {
    testWidgets('a leading swipe wakes it', (tester) async {
      final link = await _home(tester);
      final row = await _parkedRow(tester);
      await _swipe(tester, row, 120);
      await tester.tap(find.byKey(const Key('swipe-wake-$_pin')));
      await tester.pumpAndSettle();
      expect(_parked(link, _pin), isNull);
      expect(link.snapshot.agents.map((a) => a.title), contains('Release 0.1.4'));
    });

    testWidgets('a full trailing swipe asks before forgetting; Cancel keeps it, Forget forgets it', (tester) async {
      final link = await _home(tester);
      final row = await _parkedRow(tester);
      await _swipe(tester, row, -340);
      expect(find.byKey(const Key('parked-forget-confirm')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(_parked(link, _pin), isNotNull);
      await _swipe(tester, row, -340);
      await tester.tap(find.byKey(const Key('parked-forget-yes')));
      await tester.pumpAndSettle();
      expect(_parked(link, _pin), isNull);
      expect(link.snapshot.agents.map((a) => a.title), isNot(contains('Release 0.1.4')));
    });

    testWidgets('a long press offers Wake, Rename and Forget; Rename renames it', (tester) async {
      final link = await _home(tester);
      final row = await _parkedRow(tester);
      await tester.longPress(row);
      await tester.pumpAndSettle();
      final order = [
        for (final a in ['wake', 'rename', 'forget']) tester.getTopLeft(find.byKey(Key('parked-action-$a'))).dy,
      ];
      expect(order, orderedEquals([...order]..sort()));
      await tester.tap(find.byKey(const Key('parked-action-rename')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('rename-field')), 'Release 0.1.5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_parked(link, _pin)!.title, 'Release 0.1.5');
    });

    testWidgets('a box that cannot change parked sessions says so beside Rename and Forget', (tester) async {
      await _home(tester, park: false);
      final row = await _parkedRow(tester);
      await tester.longPress(row);
      await tester.pumpAndSettle();
      final why = find.textContaining("can't change parked sessions");
      expect(find.descendant(of: find.byKey(const Key('parked-action-forget')), matching: why), findsOneWidget);
      await tester.tap(find.byKey(const Key('parked-action-forget')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('parked-forget-confirm')), findsNothing, reason: 'a disabled item does nothing');
    });

    testWidgets('a screen reader gets Wake and Forget as custom actions of the row', (tester) async {
      final handle = tester.ensureSemantics();
      await _home(tester);
      final row = await _parkedRow(tester);
      final data = tester.getSemantics(row).getSemanticsData();
      final labels = {
        for (final id in data.customSemanticsActionIds ?? <int>[]) CustomSemanticsAction.getAction(id)!.label,
      };
      expect(labels, containsAll(['Wake', 'Forget']));
      handle.dispose();
    });
  });
}
