import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/security/step_up.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';

/// The design's box, with a link state the test sets: what a paired link says while the box is lost or stopped.
class _Link extends DemoLink {
  _Link(LinkStatus status) : _status = status, super(box: FakeBox.design(clock: () => designMoment));

  LinkStatus _status;
  final _statuses = StreamController<LinkStatus>.broadcast();
  int tries = 0;
  int wakes = 0;

  @override
  LinkKind get kind => LinkKind.box;

  @override
  LinkStatus get status => _status;

  @override
  Stream<LinkStatus> get statusChanges => _statuses.stream;

  void set(LinkStatus status) {
    _status = status;
    _statuses.add(status);
  }

  @override
  void wake() => wakes += 1;

  @override
  Future<void> retry() async => tries += 1;
}

final _lastLive = DateTime.utc(2026, 11, 30, 9, 41);

Future<_Link> _pump(
  WidgetTester tester,
  LinkStatus status, {
  SbFlavor flavor = SbFlavor.mocha,
  String? at,
  List<Override> overrides = const [],
}) async {
  final link = _Link(status);
  addTearDown(link.close);
  await pumpApp(tester, flavor: flavor, overrides: [boxLinkProvider.overrideWithValue(link), ...overrides]);
  if (at != null) {
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(at);
    await tester.pumpAndSettle();
  }
  return link;
}

Finder _rich(String text) => find.textContaining(text, findRichText: true);

/// A store with one paired box, the current one.
MemoryPairingStore _paired() => MemoryPairingStore(
  jsonEncode({
    'current': 'bx_1',
    'boxes': [
      KnownBox(
        base: Uri.parse('https://devbox.example.com/m/v1'),
        boxId: 'bx_1',
        deviceId: 'd_00000001',
        privateHex: DeviceKey.generate().privateHex,
        name: 'devbox',
        pairedAt: DateTime.utc(2026, 11, 2),
        deviceName: 'Fer iPhone',
      ).toJson(),
    ],
  }),
);

/// Link actions that keep what is copied.
class _CopyingActions extends LinkActions {
  const _CopyingActions(this.copied);

  final List<String> copied;

  @override
  Future<void> copy(String text) async => copied.add(text);
}

void main() {
  testWidgets('live, the head says nothing of the link', (tester) async {
    await _pump(tester, LinkStatus(LinkHealth.live, since: designMoment, lastLive: designMoment));
    expect(_rich('Offline'), findsNothing);
    expect(_rich('reconnecting'), findsNothing);
  });

  testWidgets('lost, the head says since when the box is offline, and follows the link back', (tester) async {
    final link = await _pump(
      tester,
      LinkStatus(LinkHealth.degraded, since: designMoment, lastLive: _lastLive, retryIn: const Duration(seconds: 8)),
    );
    expect(_rich('Offline since 09:41'), findsOneWidget);
    link.set(LinkStatus(LinkHealth.live, since: designMoment, lastLive: designMoment));
    await tester.pumpAndSettle();
    expect(_rich('Offline'), findsNothing);
  });

  testWidgets('stopped, the head says what is needed', (tester) async {
    await _pump(
      tester,
      LinkStatus(
        LinkHealth.needsLogin,
        since: designMoment,
        problem: const LinkProblem(LinkProblemKind.unexpected, detail: 'HTTP 403'),
      ),
    );
    expect(_rich('sign-in needed'), findsOneWidget);
  });

  testWidgets('the head opens the Box hub, whose connection row opens the connection', (tester) async {
    await _pump(tester, LinkStatus(LinkHealth.live, since: designMoment, lastLive: designMoment));
    await tester.tap(find.byKey(const Key('head-link')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('hub-connection')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('hub-connection')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hub-connection')));
    await tester.pumpAndSettle();
    expect(find.text('Connection'), findsOneWidget);
    expect(find.byKey(const Key('connection-state')), findsOneWidget);
  });

  testWidgets('reconnecting: the state, when the next try is, "Try now" wakes the link', (tester) async {
    final link = await _pump(
      tester,
      LinkStatus(LinkHealth.degraded, since: designMoment, lastLive: _lastLive, retryIn: const Duration(seconds: 8)),
      at: Routes.connection,
    );
    expect(find.text('Reconnecting'), findsOneWidget);
    expect(find.textContaining('Trying again in 8 s'), findsOneWidget);
    await tester.tap(find.byKey(const Key('connection-try')));
    expect(link.wakes, 1);
    expect(link.tries, 0);
  });

  testWidgets('sign-in needed: what to do, the problem as the client said it, "Try again" retries', (tester) async {
    final link = await _pump(
      tester,
      LinkStatus(
        LinkHealth.needsLogin,
        since: designMoment,
        problem: const LinkProblem(LinkProblemKind.unexpected, detail: 'HTTP 403 without a JSON object body'),
      ),
      at: Routes.connection,
    );
    expect(find.textContaining('Cloudflare Access'), findsOneWidget);
    await tester.tap(find.byKey(const Key('connection-try')));
    expect(link.tries, 1);
  });

  testWidgets('the technical details wait behind a disclosure, and a long press copies them', (tester) async {
    final copied = <String>[];
    await _pump(
      tester,
      LinkStatus(
        LinkHealth.needsLogin,
        since: designMoment,
        problem: const LinkProblem(LinkProblemKind.unexpected, detail: 'HTTP 403 without a JSON object body'),
      ),
      at: Routes.connection,
      overrides: [linkActionsProvider.overrideWithValue(_CopyingActions(copied))],
    );
    expect(find.text('Journal'), findsNothing);
    await tester.tap(find.byKey(const Key('connection-details')));
    await tester.pumpAndSettle();
    expect(find.text('Journal'), findsOneWidget);
    expect(find.text('Unexpected answer: HTTP 403 without a JSON object body'), findsOneWidget);
    await tester.longPress(find.byKey(const Key('connection-details')));
    await tester.pumpAndSettle();
    expect(copied.single, contains('Last problem: Unexpected answer: HTTP 403'));
    expect(find.text('Technical details copied'), findsOneWidget);
  });

  testWidgets('Pair again asks first, then pairs again at the same address', (tester) async {
    final paired = <Uri>[];
    await _pump(
      tester,
      LinkStatus(LinkHealth.degraded, since: designMoment, lastLive: _lastLive),
      at: Routes.connection,
      overrides: [
        pairingStoreProvider.overrideWithValue(_paired()),
        pairFunctionProvider.overrideWithValue((base, {required deviceName, required platform, gate}) async {
          paired.add(base);
          return Pairing(base: base, boxId: 'bx_1', deviceId: 'd_00000002', key: DeviceKey.generate(), name: 'devbox');
        }),
      ],
    );
    await tester.tap(find.byKey(const Key('connection-pair-again')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pair-again-cancel')));
    await tester.pumpAndSettle();
    expect(paired, isEmpty);
    await tester.tap(find.byKey(const Key('connection-pair-again')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pair-again-confirm')));
    await tester.pumpAndSettle();
    expect(paired, [Uri.parse('https://devbox.example.com/m/v1')]);
    final known = await ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
        .read(knownBoxesProvider.future);
    expect(known.current?.deviceId, 'd_00000002');
  });

  testWidgets('Forget this box asks, then the step-up, then forgets it here', (tester) async {
    final stepUp = FakeStepUp();
    await _pump(
      tester,
      LinkStatus(LinkHealth.degraded, since: designMoment, lastLive: _lastLive),
      at: Routes.connection,
      overrides: [pairingStoreProvider.overrideWithValue(_paired()), stepUpProvider.overrideWithValue(stepUp)],
    );
    await tester.tap(find.byKey(const Key('connection-forget')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('forget-confirm')));
    await tester.pumpAndSettle();
    expect(stepUp.asked, hasLength(1));
    final known = await ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
        .read(knownBoxesProvider.future);
    expect(known.boxes, isEmpty);
  });

  testWidgets('Forget this box: a cancelled step-up forgets nothing', (tester) async {
    await _pump(
      tester,
      LinkStatus(LinkHealth.degraded, since: designMoment, lastLive: _lastLive),
      at: Routes.connection,
      overrides: [
        pairingStoreProvider.overrideWithValue(_paired()),
        stepUpProvider.overrideWithValue(FakeStepUp(passes: false)),
      ],
    );
    await tester.tap(find.byKey(const Key('connection-forget')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('forget-confirm')));
    await tester.pumpAndSettle();
    final known = await ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
        .read(knownBoxesProvider.future);
    expect(known.boxes, hasLength(1));
    expect(find.byKey(const Key('connection-state')), findsOneWidget);
  });

  testWidgets('the demo box has nothing to reach: it offers Connect your own box', (tester) async {
    await pumpDemoApp(tester);
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.connection);
    await tester.pumpAndSettle();
    expect(find.textContaining('nothing goes over the network'), findsOneWidget);
    expect(find.byKey(const Key('connection-try')), findsNothing);
    expect(find.byKey(const Key('connection-forget')), findsNothing);
    await tester.tap(find.byKey(const Key('connection-own-box')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connect-with-code')), findsOneWidget);
  });

  testWidgets('the Box hub opens the connection', (tester) async {
    await _pump(
      tester,
      LinkStatus(LinkHealth.live, since: designMoment, lastLive: designMoment),
      at: Routes.box,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('hub-connection')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('hub-connection')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hub-connection')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connection-state')), findsOneWidget);
  });

  for (final flavor in SbFlavor.values) {
    testWidgets('the connection, reconnecting, in ${flavor.label}', (tester) async {
      await _pump(
        tester,
        LinkStatus(
          LinkHealth.degraded,
          since: designMoment,
          lastLive: _lastLive,
          retryIn: const Duration(seconds: 8),
          problem: const LinkProblem(
            LinkProblemKind.unreachable,
            detail: 'WebSocketChannelException: Connection refused (127.0.0.1:7681)',
          ),
        ),
        flavor: flavor,
        at: Routes.connection,
      );
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/connection.${flavor.name}.png'));
    });
  }

  testWidgets('the head while the box is offline', (tester) async {
    await _pump(
      tester,
      LinkStatus(LinkHealth.degraded, since: designMoment, lastLive: _lastLive, retryIn: const Duration(seconds: 8)),
    );
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sysop_offline.mocha.png'));
  });
}
