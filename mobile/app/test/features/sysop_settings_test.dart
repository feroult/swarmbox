import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';

/// The demo box seen through the Studio's read-only view: it shows the sysop's settings, and cannot change them.
class _ReadOnlyDemo extends DemoLink {
  _ReadOnlyDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  LinkKind get kind => LinkKind.studio;
}

/// The demo box refusing every change of the sysop's settings.
class _RefusingDemo extends DemoLink {
  _RefusingDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  Future<void> updateSysopSettings(UpdateSysopConfigRequest request) async =>
      throw const LinkRefusal('bad_body', 'not that one');
}

/// The demo box as a box before 1.14: its meta says no sysop settings beyond the autonomy.
class _OlderDemo extends DemoLink {
  _OlderDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  BoxMeta get meta => super.meta.copyWith(
    apiVersion: '1.13',
    sysop: MetaSysop(autonomy: super.meta.sysop!.autonomy),
  );
}

/// The demo box holding a countdown the app does not offer (set on the box) and a command template for a brain.
class _OddDemo extends DemoLink {
  _OddDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  BoxMeta get meta => super.meta.copyWith(
    sysop: super.meta.sysop!.copyWith(countdown: 2.5, brain: 'custom', brains: ['auto', 'claude', 'custom']),
  );
}

Future<(DemoLink, RecordingHaptics)> _open(WidgetTester tester, String path, {DemoLink? link}) async {
  final felt = RecordingHaptics();
  final demo = await pumpDemoApp(tester, link: link, overrides: [hapticEngineProvider.overrideWithValue(felt)]);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);
  await tester.pumpAndSettle();
  return (demo, felt);
}

Future<void> _show(WidgetTester tester, String key) async {
  await tester.scrollUntilVisible(find.byKey(Key(key)), 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

bool _checked(WidgetTester tester, String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byIcon(Icons.check_rounded)).evaluate().isNotEmpty;

Switch _switch(WidgetTester tester, String key) =>
    tester.widget<Switch>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(Switch)));

MetaSysop _sysop(DemoLink link) => link.box.meta.sysop!;

void main() {
  group('Settings › Sysop', () {
    testWidgets('under the autonomy: brain, model, countdown and summaries with their values, and two switches', (
      tester,
    ) async {
      await _open(tester, Routes.settings);
      await _show(tester, 'sysop-autocontext');
      expect(find.text('SYSOP'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('sysop-brain')), matching: find.text('Claude')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('sysop-model')), matching: find.text('claude-sonnet-4-6')),
        findsOneWidget,
      );
      expect(find.descendant(of: find.byKey(const Key('sysop-countdown')), matching: find.text('4 s')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('sysop-summaries')), matching: find.text('Automatic')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sysop-autoname-foot')), findsOneWidget);
      expect(find.byKey(const Key('sysop-autocontext-foot')), findsOneWidget);
    });

    testWidgets('the brain list puts Automatic first and checks the box\'s; a tap sends it, with a haptic', (
      tester,
    ) async {
      final (link, felt) = await _open(tester, Routes.sysopSetting('brain'));
      final rows = tester
          .widgetList(
            find.byWidgetPredicate(
              (w) => w.key is ValueKey<String> && '${(w.key! as ValueKey).value}'.startsWith('sysop-choice-brain-'),
            ),
          )
          .map((w) => (w.key! as ValueKey<String>).value)
          .toList();
      expect(rows.first, 'sysop-choice-brain-auto');
      expect(_checked(tester, 'sysop-choice-brain-claude'), isTrue);
      await _tap(tester, 'sysop-choice-brain-codex');
      expect(_sysop(link).brain, 'codex');
      expect(_checked(tester, 'sysop-choice-brain-codex'), isTrue);
      expect(felt.played, contains(SbHaptic.selection));
    });

    testWidgets('the countdown list offers 0, 2, 4, 8 and 15 s, each with what it means', (tester) async {
      final (link, _) = await _open(tester, Routes.sysopSetting('countdown'));
      for (final n in [0, 2, 4, 8, 15]) {
        expect(find.byKey(Key('sysop-choice-countdown-$n')), findsOneWidget);
      }
      expect(find.text('At once'), findsOneWidget);
      expect(_checked(tester, 'sysop-choice-countdown-4'), isTrue);
      await _tap(tester, 'sysop-choice-countdown-15');
      expect(_sysop(link).countdown, 15);
    });

    testWidgets('summaries: Automatic, Always, Never; Never sends off', (tester) async {
      final (link, _) = await _open(tester, Routes.sysopSetting('summaries'));
      expect(find.text('Always'), findsOneWidget);
      await _tap(tester, 'sysop-choice-summaries-never');
      expect(_sysop(link).summaries, SummariesMode.off);
    });

    testWidgets('the model list sends the model the box offers', (tester) async {
      final (link, _) = await _open(tester, Routes.sysopSetting('model'));
      await _tap(tester, 'sysop-choice-model-qwen3-8b');
      expect(_sysop(link).model, 'qwen3-8b');
    });

    testWidgets('a switch sends its value and follows the box', (tester) async {
      final (link, felt) = await _open(tester, Routes.settings);
      await _show(tester, 'sysop-autoname');
      await _tap(tester, 'sysop-autoname-switch');
      expect(_sysop(link).autoname, isFalse);
      expect(_switch(tester, 'sysop-autoname-switch').value, isFalse);
      expect(felt.played, contains(SbHaptic.selection));
    });

    testWidgets('a refusal is said and the check stays', (tester) async {
      await _open(tester, Routes.sysopSetting('brain'), link: _RefusingDemo());
      await _tap(tester, 'sysop-choice-brain-codex');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(_checked(tester, 'sysop-choice-brain-claude'), isTrue);
    });

    testWidgets('read-only, the rows show their values, push nothing, and say they are changed on the box', (
      tester,
    ) async {
      await _open(tester, Routes.settings, link: _ReadOnlyDemo());
      await _show(tester, 'sysop-settings-foot');
      expect(find.text('Changed on the box; this phone shows them.'), findsOneWidget);
      await _show(tester, 'sysop-brain');
      // A row that does nothing takes no touch (the tap falls through it).
      await tester.tap(find.byKey(const Key('sysop-brain')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sysop-choice-list-brain')), findsNothing);
      await _show(tester, 'sysop-autoname-switch');
      expect(_switch(tester, 'sysop-autoname-switch').onChanged, isNull);
    });

    testWidgets('a box before 1.14 shows the autonomy alone', (tester) async {
      await _open(tester, Routes.settings, link: _OlderDemo());
      await _show(tester, 'autonomy');
      expect(find.byKey(const Key('sysop-settings')), findsNothing);
      expect(find.text('SYSOP AUTONOMY'), findsOneWidget);
    });

    testWidgets('a countdown and a brain set on the box show checked, and are not offered', (tester) async {
      await _open(tester, Routes.sysopSetting('countdown'), link: _OddDemo());
      expect(_checked(tester, 'sysop-choice-countdown-2.5'), isTrue);
      expect(find.text('2.5 s'), findsOneWidget);
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
          .read(routerProvider)
          .go(Routes.sysopSetting('brain'));
      await tester.pumpAndSettle();
      expect(_checked(tester, 'sysop-choice-brain-custom'), isTrue);
      expect(find.text('Custom command'), findsOneWidget);
    });
  });
}
