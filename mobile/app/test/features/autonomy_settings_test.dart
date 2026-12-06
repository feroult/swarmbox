import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/security/step_up.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show Autonomy;

import '../support/app_harness.dart';
import '../support/fakes.dart';

/// The demo box seen through the Studio's read-only view: it shows the sysop, and cannot change it.
class _ReadOnlyDemo extends DemoLink {
  _ReadOnlyDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  LinkKind get kind => LinkKind.studio;
}

/// The demo box refusing the change, as a box does when this device may not.
class _RefusingDemo extends DemoLink {
  _RefusingDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  Future<void> updateSysopConfig(Autonomy autonomy) async => throw const LinkRefusal('read_only', 'not from here');
}

Future<DemoLink> _open(WidgetTester tester, String path, {DemoLink? link, StepUp? stepUp}) async {
  final demo = await pumpDemoApp(tester, link: link, stepUp: stepUp);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);
  await tester.pumpAndSettle();
  return demo;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Autonomy? _boxAutonomy(DemoLink link) => link.box.snapshot.sysop?.autonomy;

bool _checked(WidgetTester tester, String level) => find
    .descendant(of: find.byKey(Key('autonomy-$level')), matching: find.byIcon(Icons.check_rounded))
    .evaluate()
    .isNotEmpty;

void main() {
  group('Settings › Autonomy', () {
    testWidgets('Settings pushes the list, the box\'s level checked', (tester) async {
      await _open(tester, Routes.settings);
      await _tap(tester, 'autonomy');
      expect(find.byKey(const Key('autonomy-list')), findsOneWidget);
      expect(_checked(tester, 'confirmRisky'), isTrue);
    });

    testWidgets('less autonomy is sent at once, without a step-up', (tester) async {
      final stepUp = FakeStepUp();
      final link = await _open(tester, Routes.autonomy, stepUp: stepUp);
      await _tap(tester, 'autonomy-confirmAll');
      expect(_boxAutonomy(link), Autonomy.confirmAll);
      expect(_checked(tester, 'confirmAll'), isTrue);
      expect(stepUp.asked, isEmpty);
      expect(find.byKey(const Key('autonomy-raise-dialog')), findsNothing);
    });

    testWidgets('more autonomy asks first: Cancel sends nothing; Change, then the biometric, sends it', (tester) async {
      final stepUp = FakeStepUp();
      final link = await _open(tester, Routes.autonomy, stepUp: stepUp);
      await _tap(tester, 'autonomy-fullAuto');
      expect(find.byKey(const Key('autonomy-raise-dialog')), findsOneWidget);
      await _tap(tester, 'autonomy-raise-cancel');
      expect(_boxAutonomy(link), Autonomy.confirmRisky);
      expect(stepUp.asked, isEmpty);

      await _tap(tester, 'autonomy-fullAuto');
      await _tap(tester, 'autonomy-raise-confirm');
      expect(stepUp.asked, hasLength(1));
      expect(_boxAutonomy(link), Autonomy.fullAuto);
      expect(_checked(tester, 'fullAuto'), isTrue);
    });

    testWidgets('a failed biometric sends nothing', (tester) async {
      final link = await _open(tester, Routes.autonomy, stepUp: FakeStepUp(passes: false));
      await _tap(tester, 'autonomy-auto');
      await _tap(tester, 'autonomy-raise-confirm');
      expect(_boxAutonomy(link), Autonomy.confirmRisky);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('without a biometric, the step-up sheet with the exact change is the confirm', (tester) async {
      final link = await _open(tester, Routes.autonomy, stepUp: FakeStepUp(kind_: StepUpKind.confirm));
      await _tap(tester, 'autonomy-auto');
      expect(find.byKey(const Key('autonomy-raise-dialog')), findsNothing);
      expect(find.byKey(const Key('step-up-sheet')), findsOneWidget);
      await _tap(tester, 'step-up-confirm');
      expect(_boxAutonomy(link), Autonomy.auto);
    });

    testWidgets('a refusal from the box is said, and the level stays', (tester) async {
      await _open(tester, Routes.autonomy, link: _RefusingDemo());
      await _tap(tester, 'autonomy-confirmAll');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(_checked(tester, 'confirmRisky'), isTrue);
    });

    testWidgets('where this phone cannot change it, Settings only shows it and says where it is changed', (
      tester,
    ) async {
      await _open(tester, Routes.settings, link: _ReadOnlyDemo());
      expect(find.byKey(const Key('autonomy-foot')), findsOneWidget);
      await _tap(tester, 'autonomy');
      expect(find.byKey(const Key('autonomy-list')), findsNothing);
      expect(find.byKey(const Key('settings')), findsOneWidget);
    });
  });
}
