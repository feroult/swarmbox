import 'dart:io';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

final _redirect = Uri.parse('dev.swarmbox.app:/oauth/callback');

/// The person in the browser: signs in (the fake Access approves) and is sent back; [tamper] changes where to.
BrowserLogin _browser({Uri Function(Uri back)? tamper, List<Uri>? opened}) => (url, {required callbackScheme}) async {
  opened?.add(url);
  expect(callbackScheme, 'dev.swarmbox.app');
  final client = HttpClient();
  try {
    final request = await client.getUrl(url)
      ..followRedirects = false;
    final response = await request.close();
    await response.drain<void>();
    final back = Uri.parse(response.headers.value('location')!);
    return tamper == null ? back : tamper(back);
  } finally {
    client.close();
  }
};

void main() {
  late FakeBoxServer server;

  setUp(() async {
    server = await FakeBoxServer.start(FakeBox.design())
      ..access = true;
    addTearDown(server.close);
  });

  Future<AccessRequired> challenge() async {
    final api = BoxApi(server.base, retries: 0);
    addTearDown(api.close);
    try {
      await api.meta();
    } on AccessRequired catch (e) {
      return e;
    }
    throw StateError('Access did not answer');
  }

  Future<AccessGate> signedIn({void Function(String?)? onRefreshToken, DateTime Function()? clock}) async {
    final client = await AccessClient.discover(
      await challenge(),
      redirectUri: _redirect,
      resource: server.base.toString(),
    );
    final gate = AccessGate(client, onRefreshToken: onRefreshToken, clock: clock);
    addTearDown(gate.close);
    await gate.signIn(_browser());
    return gate;
  }

  test('a 401 of Access is read from its WWW-Authenticate; any other answer is not one', () {
    const header =
        'Bearer realm="OAuth", error="invalid_token", resource_metadata="https://web.example.com/.well-known/x"';
    expect(accessRequiredOf(401, header)?.resourceMetadata, Uri.parse('https://web.example.com/.well-known/x'));
    expect(accessRequiredOf(403, header), isNull);
    expect(accessRequiredOf(401, 'Basic realm="x"'), isNull);
    expect(accessRequiredOf(401, 'Bearer realm="OAuth"'), isNull);
    expect(accessRequiredOf(401, null), isNull);
  });

  test('the box behind Access answers AccessRequired, not a box error', () async {
    expect((await challenge()).resourceMetadata.path, '/.well-known/cloudflare-access-protected-resource/m/v1');
  });

  test('discovery registers the app as a public client with its redirect URI', () async {
    final client = await AccessClient.discover(
      await challenge(),
      redirectUri: _redirect,
      resource: server.base.toString(),
    );
    expect(server.accessClients[client.clientId], [_redirect.toString()]);
    expect(AccessClient.fromJson(client.toJson()).toJson(), client.toJson());
  });

  test('signed in: PKCE S256, the resource, and the token in cf-access-token opens /m/v1', () async {
    final opened = <Uri>[];
    final client = await AccessClient.discover(
      await challenge(),
      redirectUri: _redirect,
      resource: server.base.toString(),
    );
    final gate = AccessGate(client);
    addTearDown(gate.close);
    await gate.signIn(_browser(opened: opened));
    final q = opened.single.queryParameters;
    expect(q['code_challenge_method'], 'S256');
    expect(q['resource'], server.base.toString());
    expect(q['code_challenge'], isNot(contains('=')));
    expect(gate.signedIn, isTrue);
    final headers = await gate.headers();
    expect(headers.keys, [accessTokenHeader]);
    final api = BoxApi(server.base, headers: gate.headers);
    addTearDown(api.close);
    expect((await api.meta()).name, 'devbox');
  });

  test('a browser that comes back with another state, or with a refusal, is no sign-in', () async {
    final client = await AccessClient.discover(
      await challenge(),
      redirectUri: _redirect,
      resource: server.base.toString(),
    );
    final gate = AccessGate(client);
    addTearDown(gate.close);
    final forged = _browser(tamper: (back) => back.replace(queryParameters: {...back.queryParameters, 'state': 'x'}));
    await expectLater(gate.signIn(forged), throwsA(isA<AccessSignInNeeded>()));
    server.accessDenies = true;
    await expectLater(gate.signIn(_browser()), throwsA(isA<AccessSignInNeeded>()));
    expect(gate.signedIn, isFalse);
  });

  test('a code works once', () async {
    final client = await AccessClient.discover(
      await challenge(),
      redirectUri: _redirect,
      resource: server.base.toString(),
    );
    Uri? back;
    final gate = AccessGate(client);
    addTearDown(gate.close);
    await gate.signIn(_browser(tamper: (b) => back = b));
    final again = AccessGate(client);
    addTearDown(again.close);
    // The same code, with the second gate's own state: the token endpoint refuses a used code (and a wrong verifier).
    await expectLater(
      again.signIn(
        (url, {required callbackScheme}) async =>
            back!.replace(queryParameters: {...back!.queryParameters, 'state': url.queryParameters['state']}),
      ),
      throwsA(isA<AccessSignInNeeded>()),
    );
  });

  test('the access token is refreshed before it ends, and the refresh token rotates and is kept', () async {
    final kept = <String?>[];
    var now = DateTime(2026, 11, 30, 10);
    final gate = await signedIn(onRefreshToken: kept.add, clock: () => now);
    final first = (await gate.headers())[accessTokenHeader];
    final calls = server.tokenCalls;
    now = now.add(const Duration(minutes: 14, seconds: 30)); // within a minute of its end
    final second = (await gate.headers())[accessTokenHeader];
    expect(second, isNot(first));
    expect(server.tokenCalls, calls + 1);
    expect(kept, hasLength(2), reason: 'the first refresh token, then its rotation');
    expect(server.refreshTokens, {kept.last}, reason: 'the old refresh token is spent');
  });

  test('a refresh token Access no longer takes means the browser again', () async {
    final kept = <String?>[];
    final gate = await signedIn(onRefreshToken: kept.add);
    server.refreshTokens.clear();
    gate.dropAccessToken();
    await expectLater(gate.headers(), throwsA(isA<AccessSignInNeeded>()));
    expect(kept.last, isNull, reason: 'the dead refresh token is forgotten');
    expect(gate.signedIn, isFalse);
  });

  test('a kept refresh token is read once, at the first call, and gives a token', () async {
    final first = await signedIn();
    final kept = server.refreshTokens.single;
    var reads = 0;
    final later = AccessGate(
      first.client,
      loadRefreshToken: () async {
        reads += 1;
        return kept;
      },
    );
    addTearDown(later.close);
    expect(later.signedIn, isTrue);
    expect((await later.headers()).keys, [accessTokenHeader]);
    await later.headers();
    expect(reads, 1);
  });

  test('sign-out revokes the refresh token at Access', () async {
    final gate = await signedIn();
    expect(server.refreshTokens, hasLength(1));
    await gate.signOut();
    expect(server.refreshTokens, isEmpty);
    expect(gate.signedIn, isFalse);
  });

  test(
    'a paired device behind Access: pairing, its login, the snapshot and the socket all carry the Access token',
    () async {
      server
        ..auth = true
        ..codes.add('AAAAAAAAAAAAAAAAAAAAAA');
      final gate = await signedIn();
      final pairing = await pairDevice(
        server.base,
        code: 'AAAAAAAAAAAAAAAAAAAAAA',
        deviceName: 'Phone',
        platform: 'android',
        gate: gate.headers,
      );
      final session = BoxSession(pairing, gate: gate.headers);
      addTearDown(session.close);
      expect((await session.snapshot()).agents, isNotEmpty);
      final socket = EventSocket(
        server.base,
        headers: () async => {...await gate.headers(), 'Authorization': 'Bearer ${session.token}'},
      );
      addTearDown(socket.close);
      final hello = socket.signals.firstWhere((s) => s is SocketConnected);
      socket.start(server.box.snapshot.headSeq);
      await hello.timeout(const Duration(seconds: 5));
      // Without the Access token, the socket never opens.
      final bare = EventSocket(server.base, headers: () => {'Authorization': 'Bearer ${session.token}'});
      addTearDown(bare.close);
      final down = bare.signals.firstWhere((s) => s is SocketDown);
      bare.start(Seq.parse(server.box.snapshot.headSeq.toString()));
      await down.timeout(const Duration(seconds: 5));
    },
  );
}
