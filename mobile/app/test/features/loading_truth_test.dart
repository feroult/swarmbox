import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/features/common/presentation/screen_frame.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

/// The demo box behind a link that has not answered yet (M70): no meta, no state heard, until [arrive]; then the box as
/// it is, live. [without] are capabilities its meta lacks once it answers.
class _Late extends DemoLink {
  _Late({this.without = const {}}) : super(box: FakeBox.design(clock: () => designMoment)) {
    _forward = super.changes.listen((s) {
      if (answered) _answers.add(s);
    });
  }

  final Set<String> without;
  bool answered = false;
  final _answers = StreamController<Snapshot>.broadcast();
  final _statuses = StreamController<LinkStatus>.broadcast();
  late final StreamSubscription<Snapshot> _forward;

  void arrive() {
    answered = true;
    _statuses.add(status);
    _answers.add(box.snapshot);
  }

  @override
  bool get metaKnown => answered;

  @override
  Stream<Snapshot> get changes => _answers.stream;

  @override
  LinkStatus get status => answered
      ? LinkStatus(LinkHealth.live, since: designMoment, lastLive: designMoment)
      : LinkStatus(LinkHealth.connecting, since: designMoment);

  @override
  Stream<LinkStatus> get statusChanges => _statuses.stream;

  @override
  Set<String> get capabilities => answered ? super.capabilities.difference(without) : const {};

  @override
  Future<void> close() async {
    await _forward.cancel();
    await _answers.close();
    await _statuses.close();
    await super.close();
  }
}

Future<_Late> _open(WidgetTester tester, String path, {Set<String> without = const {}}) async {
  final link = _Late(without: without);
  // The state as the app hears it: nothing until the box answers (a demo link always has one at hand).
  await pumpDemoApp(tester, link: link, overrides: [boxSnapshotProvider.overrideWith((ref) => link.changes)]);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return link;
}

Future<void> _answer(WidgetTester tester, _Late link) async {
  link.arrive();
  await tester.pumpAndSettle();
}

void main() {
  group('the Lens', () {
    testWidgets('loading, then loaded, then closed', (tester) async {
      final link = await _open(tester, Routes.lens('t4'));
      expect(find.byKey(const Key('lens-skeleton')), findsOneWidget);
      expect(find.byKey(const Key('lens-closed')), findsNothing, reason: 'unknown is not closed');

      await _answer(tester, link);
      expect(find.byKey(const Key('lens-body')), findsOneWidget);

      link.box.closeAgent('t4', dropPin: true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('lens-closed')), findsOneWidget);
    });

    testWidgets('loading, then a tab the box does not have: closed', (tester) async {
      final link = await _open(tester, Routes.lens('gone'));
      expect(find.byKey(const Key('lens-skeleton')), findsOneWidget);
      await _answer(tester, link);
      expect(find.byKey(const Key('lens-closed')), findsOneWidget);
    });

    testWidgets('while the paired boxes load, the skeleton, never closed', (tester) async {
      await pumpApp(
        tester,
        overrides: [boxLinkSettledProvider.overrideWithValue(false), boxLinkProvider.overrideWithValue(null)],
      );
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens('t1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('lens-skeleton')), findsOneWidget);
      expect(find.byKey(const Key('lens-closed')), findsNothing);
    });
  });

  group('Usage', () {
    testWidgets('loading, then the figures', (tester) async {
      final link = await _open(tester, Routes.usage);
      expect(find.byKey(const Key('usage-loading')), findsOneWidget);
      expect(find.byKey(const Key('usage-unsupported')), findsNothing, reason: 'unknown is not "not reported"');
      await _answer(tester, link);
      expect(find.byKey(const Key('usage-hero-number')), findsOneWidget);
    });

    testWidgets('loading, then a box that does not report usage', (tester) async {
      final link = await _open(tester, Routes.usage, without: {BoxCapability.usage});
      expect(find.byKey(const Key('usage-loading')), findsOneWidget);
      await _answer(tester, link);
      expect(find.byKey(const Key('usage-unsupported')), findsOneWidget);
    });
  });

  group('Previews', () {
    testWidgets('loading, then the list', (tester) async {
      final link = await _open(tester, Routes.previews);
      expect(find.byType(LoadingSlot), findsOneWidget);
      expect(find.textContaining('does not serve its previews'), findsNothing);
      await _answer(tester, link);
      expect(find.byKey(const Key('preview-5173-row')), findsOneWidget);
    });

    testWidgets('loading, then a box that does not serve previews', (tester) async {
      final link = await _open(tester, Routes.previews, without: {BoxCapability.previews});
      expect(find.byType(LoadingSlot), findsOneWidget);
      await _answer(tester, link);
      expect(find.textContaining('does not serve its previews'), findsOneWidget);
    });
  });

  group('the Box hub', () {
    testWidgets('loading: its rows hold their place; loaded: their values', (tester) async {
      final link = await _open(tester, Routes.box);
      expect(find.byKey(const Key('hub-previews')), findsOneWidget);
      expect(find.byKey(const Key('hub-usage')), findsOneWidget);
      expect(find.byKey(const Key('hub-pending')), findsNWidgets(2));
      await _answer(tester, link);
      expect(find.byKey(const Key('hub-pending')), findsNothing);
      expect(find.byKey(const Key('hub-usage')), findsOneWidget);
    });

    testWidgets('loading, then a box without usage: its row goes', (tester) async {
      final link = await _open(tester, Routes.box, without: {BoxCapability.usage});
      expect(find.byKey(const Key('hub-usage')), findsOneWidget);
      await _answer(tester, link);
      expect(find.byKey(const Key('hub-usage')), findsNothing);
      expect(find.byKey(const Key('hub-previews')), findsOneWidget);
    });
  });
}
