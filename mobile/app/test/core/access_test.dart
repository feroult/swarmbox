import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/access.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox/features/connection/application/connection_provider.dart';
import 'package:swarmbox/features/pairing/application/connect_controller.dart';
import 'package:swarmbox/features/pairing/domain/pairing.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

const _code = 'AAAAAAAAAAAAAAAAAAAAAA';

/// The person in the browser: the fake Access approves, and the browser is sent back to the app's scheme.
Future<Uri> _browser(Uri url, {required String callbackScheme}) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(url)
      ..followRedirects = false;
    final response = await request.close();
    await response.drain<void>();
    return Uri.parse(response.headers.value('location')!);
  } finally {
    client.close();
  }
}

void main() {
  late FakeBoxServer server;
  late MemoryPairingStore store;
  late ProviderContainer c;

  // flutter test answers every HTTP call 400 by default; these talk to a real server on 127.0.0.1.
  setUpAll(() {
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
  });

  setUp(() async {
    server = await FakeBoxServer.start(FakeBox.design())
      ..auth = true
      ..access = true
      ..codes.add(_code);
    addTearDown(server.close);
    store = MemoryPairingStore();
    c = ProviderContainer(
      overrides: [pairingStoreProvider.overrideWithValue(store), browserLoginProvider.overrideWithValue(_browser)],
    );
    addTearDown(c.dispose);
    await c.read(knownBoxesProvider.future);
  });

  Future<LinkStatus> reach(LinkHealth health) async {
    final link = c.read(boxLinkProvider)!;
    if (link.status.health == health) return link.status;
    return link.statusChanges.firstWhere((s) => s.health == health).timeout(const Duration(seconds: 10));
  }

  test(
    'pairing a box behind Access signs in first, needs no code, and keeps the client and the refresh token apart',
    () async {
      final box = await c.read(knownBoxesProvider.notifier).pair(server.base, deviceName: 'Phone');
      expect(server.codes, [_code], reason: 'through the login, no code (plan D-n)');
      expect(box.access, isNotNull);
      expect(server.accessClients[box.access!.clientId], [accessRedirect.toString()]);
      expect(store.keys[accessRefreshKey(box.boxId)], isIn(server.refreshTokens));
      expect(store.value, isNot(contains(store.keys[accessRefreshKey(box.boxId)]!)), reason: 'not in the boxes list');
    },
  );

  test('the paired box is followed live through Access, and a rotated refresh token is kept', () async {
    final box = await c.read(knownBoxesProvider.notifier).pair(server.base, code: _code, deviceName: 'Phone');
    c.listen(boxLinkProvider, (_, _) {});
    await reach(LinkHealth.live);
    expect(c.read(boxLinkProvider)!.snapshot!.agents, isNotEmpty);
    final first = store.keys[accessRefreshKey(box.boxId)];
    // Access ends the token early: the link refreshes it and goes on.
    server.expireAccessTokens();
    final lost = reach(LinkHealth.degraded);
    await server.dropSockets();
    await lost;
    await reach(LinkHealth.live);
    expect(store.keys[accessRefreshKey(box.boxId)], isNot(first), reason: 'rotated, and kept');
  });

  test('a refresh token Access no longer takes: sign-in needed, and "Sign in" in the browser brings it back', () async {
    await c.read(knownBoxesProvider.notifier).pair(server.base, code: _code, deviceName: 'Phone');
    c.listen(boxLinkProvider, (_, _) {});
    await reach(LinkHealth.live);
    server
      ..refreshTokens.clear()
      ..expireAccessTokens();
    await server.dropSockets();
    final stopped = await reach(LinkHealth.needsLogin);
    expect(stopped.problem, contains('Cloudflare Access'));
    expect(c.read(connectionInfoProvider)!.canSignIn, isTrue);
    await c.read(connectionActionsProvider).signIn();
    await reach(LinkHealth.live);
  });

  test('a box that went behind Access after its pairing gets its client at the sign-in', () async {
    server.access = false;
    final box = await c.read(knownBoxesProvider.notifier).pair(server.base, code: _code, deviceName: 'Phone');
    expect(box.access, isNull);
    c.listen(boxLinkProvider, (_, _) {});
    await reach(LinkHealth.live);
    server.access = true;
    await server.dropSockets();
    await reach(LinkHealth.needsLogin);
    final before = c.read(boxLinkProvider);
    expect((before! as PairedLink).canSignIn, isTrue);
    await c.read(connectionActionsProvider).signIn();
    expect(c.read(knownBoxesProvider).value!.current!.access, isNotNull);
    expect(c.read(boxLinkProvider), isNot(same(before)), reason: 'made again, with its gate');
    await reach(LinkHealth.live);
  });

  test('a sign-in that did not finish is said as such at pairing', () async {
    server.accessDenies = true;
    await expectLater(
      c.read(knownBoxesProvider.notifier).pair(server.base, code: _code, deviceName: 'Phone'),
      throwsA(isA<AccessSignInNeeded>()),
    );
    expect(failureOf(const AccessSignInNeeded('access_denied')), PairFailure.signInUnfinished);
    expect(server.codes, contains(_code), reason: 'the code was not spent');
  });
}
