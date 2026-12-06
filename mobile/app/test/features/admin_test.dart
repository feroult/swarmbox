import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/features/admin/application/admin_provider.dart';
import 'package:swarmbox/features/admin/data/demo_admin_source.dart';
import 'package:swarmbox/features/admin/domain/admin.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

/// Opens [path] in the app's router, and lets it show (a running job spins, so the app never settles).
Future<void> _go(WidgetTester tester, String path) async {
  _container(tester).read(routerProvider).go(path);
  await _pump(tester);
}

Future<void> _pump(WidgetTester tester, [Duration total = const Duration(milliseconds: 800)]) async {
  for (var t = Duration.zero; t < total; t += const Duration(milliseconds: 100)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

List<AdminJob> _jobs(WidgetTester tester) => _container(tester).read(adminJobsProvider);

/// Lets the demo's job run to its end (each phase a few seconds).
Future<void> _finish(WidgetTester tester) => _pump(tester, const Duration(seconds: 16));

void main() {
  group('the Box hub', () {
    testWidgets('lists Stacks, Packages, Addons, Local models and Restart, each with its state', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.box);
      await tester.scrollUntilVisible(find.byKey(const Key('hub-restart')), 200);
      for (final key in ['hub-stacks', 'hub-packages', 'hub-addons', 'hub-models', 'hub-restart']) {
        expect(find.byKey(Key(key)), findsOneWidget);
      }
      expect(find.descendant(of: find.byKey(const Key('hub-stacks')), matching: find.text('1 to trust')), findsOne);
      expect(
        find.descendant(of: find.byKey(const Key('hub-models')), matching: find.text('qwen3-8b loaded')),
        findsOne,
      );
      await tester.tap(find.byKey(const Key('hub-stacks')));
      await _pump(tester);
      expect(find.byKey(const Key('stack-~/shop/mobile')), findsOneWidget);
    });

    testWidgets('a phone paired without administration is told how to allow it, and gets no rows', (tester) async {
      await pumpDemoApp(tester, overrides: [adminAccessProvider.overrideWithValue(AdminAccess.notAllowed)]);
      await _go(tester, Routes.box);
      await tester.scrollUntilVisible(find.byKey(const Key('hub-admin-not-allowed')), 200);
      expect(find.text('Not allowed'), findsOneWidget);
      expect(find.textContaining('pair it again and allow Administration'), findsOneWidget);
      expect(find.byKey(const Key('hub-stacks')), findsNothing);
    });
  });

  group('jobs', () {
    testWidgets('a long write opens its sheet; hidden, it keeps running with a ring in the hub until it ends', (
      tester,
    ) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.adminPackages);
      await tester.enterText(find.byKey(const Key('admin-search')), 'kubectl');
      await _pump(tester);
      await tester.tap(find.byKey(const Key('package-kubectl')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('package-add')));
      await _pump(tester);
      expect(find.byKey(const Key('job-sheet')), findsOneWidget);
      expect(find.text('Add kubectl'), findsOneWidget);

      await tester.tap(find.byKey(const Key('job-hide')));
      await _pump(tester);
      expect(find.byKey(const Key('job-sheet')), findsNothing);
      final job = _jobs(tester).single;
      expect(job.running, isTrue);

      await _go(tester, Routes.box);
      await tester.scrollUntilVisible(find.byKey(Key('hub-job-${job.id}')), 200);
      expect(find.byKey(Key('hub-job-${job.id}')), findsOneWidget);

      await _finish(tester);
      expect(find.byKey(Key('hub-job-${job.id}')), findsNothing);
      expect(_jobs(tester).single.state, AdminJobState.ok);
      expect(find.descendant(of: find.byKey(const Key('hub-packages')), matching: find.text('4 installed')), findsOne);
    });

    testWidgets('Cancel asks a destructive confirm: Keep running keeps it, Cancel job stops it', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.adminStacks);
      await tester.tap(find.byKey(const Key('stack-~/shop/mobile')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('trust-confirm')));
      await _pump(tester);

      await tester.tap(find.byKey(const Key('job-cancel')));
      await _pump(tester);
      await tester.tap(find.text('Keep running'));
      await _pump(tester);
      expect(_jobs(tester).single.running, isTrue);

      await tester.tap(find.byKey(const Key('job-cancel')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('job-cancel-confirm')));
      await _pump(tester);
      expect(_jobs(tester).single.state, AdminJobState.cancelled);
      expect(find.byKey(const Key('job-cancel')), findsNothing);
    });

    testWidgets('without the step-up nothing is sent', (tester) async {
      await pumpDemoApp(tester, stepUp: FakeStepUp(passes: false));
      await _go(tester, Routes.adminAddons);
      await tester.tap(find.byKey(const Key('addon-switch-opencode')));
      await _pump(tester);
      expect(_jobs(tester), isEmpty);
      expect(find.byKey(const Key('job-sheet')), findsNothing);
    });
  });

  group('stacks', () {
    testWidgets('a project waiting for trust is an Inbox item, counted, that trusts and builds it after a confirm', (
      tester,
    ) async {
      await pumpDemoApp(tester);
      await _pump(tester);
      expect(
        tester
            .widget<Text>(
              find.descendant(of: find.byKey(const Key('to-inbox')), matching: find.byKey(const Key('needs-you'))),
            )
            .data,
        '3',
      );
      await tester.tap(find.byKey(const Key('to-inbox')));
      await _pump(tester);
      final action = find.byKey(const Key('trust-action-~/shop/mobile'));
      await tester.drag(find.byKey(const Key('inbox-sheet')), const Offset(0, -400));
      await _pump(tester);
      await tester.ensureVisible(action);
      await _pump(tester);
      await tester.tap(action);
      await _pump(tester);
      expect(find.text('Trust ~/shop/mobile?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('trust-confirm')));
      await _pump(tester);
      expect(find.byKey(const Key('job-sheet')), findsOneWidget);
      expect(_jobs(tester).single.kind, AdminJobKind.stackTrust);
      expect(find.byKey(const Key('trust-~/shop/mobile')), findsNothing);
    });

    testWidgets('a project swipes to Build again; Free space confirms how much', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.adminStacks);
      await tester.drag(find.byKey(const Key('stack-~/shop-api')), const Offset(-160, 0));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('stack-build-~/shop-api')));
      await _pump(tester);
      expect(_jobs(tester).single.kind, AdminJobKind.stackBuild);
      await tester.tap(find.byKey(const Key('job-hide')));
      await _pump(tester);

      await tester.tap(find.byKey(const Key('stacks-free-space')));
      await _pump(tester);
      expect(find.text('Free 1.0 GB?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('free-space-confirm')));
      await _pump(tester);
      expect(_jobs(tester).map((j) => j.kind), contains(AdminJobKind.stackGc));
    });
  });

  group('packages', () {
    testWidgets('an installed package swipes to Remove, which asks a destructive confirm', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.adminPackages);
      await tester.drag(find.byKey(const Key('package-jq')), const Offset(-160, 0));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('package-remove-jq')));
      await _pump(tester);
      expect(find.text('Remove jq?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('package-remove-confirm')));
      await _pump(tester);
      expect(_jobs(tester).single.kind, AdminJobKind.packageRemove);
    });
  });

  group('addons', () {
    testWidgets('a switch starts its job, and the footer names what restarts the service', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.adminAddons);
      expect(find.textContaining('Turning voice, local-models on or off restarts'), findsOneWidget);
      await tester.tap(find.byKey(const Key('addon-switch-opencode')));
      await _pump(tester);
      expect(_jobs(tester).single.kind, AdminJobKind.addonEnable);
    });
  });

  group('local models', () {
    testWidgets('a tap offers Load, Make default and Remove, which confirms first', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.adminModels);
      await tester.tap(find.byKey(const Key('model-qwen3-4b')));
      await _pump(tester);
      for (final key in ['model-load', 'model-default', 'model-remove']) {
        expect(find.byKey(Key(key)), findsOneWidget);
      }
      expect(find.byKey(const Key('model-unload')), findsNothing);
      await tester.tap(find.byKey(const Key('model-remove')));
      await _pump(tester);
      expect(find.text('Remove qwen3-4b?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('model-remove-confirm')));
      await _pump(tester);
      expect(_jobs(tester).single.kind, AdminJobKind.modelRemove);
    });

    testWidgets('a model found shows its headroom check before the download', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.adminModelAdd);
      await tester.enterText(find.byKey(const Key('admin-search')), 'qwen3');
      await _pump(tester);
      await tester.tap(find.byKey(const Key('model-hit-Qwen/Qwen3-32B-GGUF')));
      await _pump(tester);
      expect(find.textContaining('It does not fit'), findsOneWidget);
      expect(find.text('Download anyway'), findsOneWidget);
      await tester.tapAt(const Offset(195, 100)); // the scrim
      await _pump(tester);

      await tester.tap(find.byKey(const Key('model-hit-Qwen/Qwen3-8B-GGUF')));
      await _pump(tester);
      expect(find.textContaining('It fits'), findsOneWidget);
      await tester.tap(find.byKey(const Key('model-download')));
      await _pump(tester);
      expect(_jobs(tester).single.kind, AdminJobKind.modelAdd);
      expect(find.byKey(const Key('job-sheet')), findsOneWidget);
    });
  });

  testWidgets('Restart: a destructive confirm, then a reconnecting screen that comes back and closes by itself', (
    tester,
  ) async {
    final link = await pumpDemoApp(tester);
    await _go(tester, Routes.box);
    await tester.scrollUntilVisible(find.byKey(const Key('hub-restart')), 200);
    await tester.tap(find.byKey(const Key('hub-restart')));
    await _pump(tester);
    expect(find.text('Restart the box?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('restart-confirm')));
    await _pump(tester);
    expect(find.byKey(const Key('restart-down')), findsOneWidget);
    expect(link.offline, isTrue);

    await _pump(tester, demoRestartDowntime + restartBackHoldForTests);
    expect(find.byKey(const Key('restart-screen')), findsNothing);
    expect(find.byKey(const Key('box-hub')), findsOneWidget);
  });

  group('the demo box', () {
    test('refuses the destructive writes without confirm, as the box does', () async {
      final source = DemoAdminSource();
      addTearDown(source.dispose);
      await expectLater(source.stackGc(confirm: false), throwsA(isA<LinkRefusal>()));
      await expectLater(source.model('qwen3-4b', ModelAction.remove), throwsA(isA<LinkRefusal>()));
    });

    test('a box of 1.11 or later speaks administration', () {
      expect(speaksAtLeast('1.11', 1, 11), isTrue);
      expect(speaksAtLeast('1.12', 1, 11), isTrue);
      expect(speaksAtLeast('2.0', 1, 11), isTrue);
      expect(speaksAtLeast('1.10', 1, 11), isFalse);
    });
  });
}

/// The restart screen's own hold, and a margin.
const restartBackHoldForTests = Duration(seconds: 2);
