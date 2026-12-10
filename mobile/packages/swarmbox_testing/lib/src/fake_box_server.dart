import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

/// A [FakeBox] behind `/m/v1` on 127.0.0.1, on a port the system picks: what the client tests talk to. It records
/// what it was asked and lets a test break things: drop the sockets, lose one live frame, fall silent, fail a call.
class FakeBoxServer {
  FakeBoxServer._(this.box, this._server, this.heartbeatS) {
    _server.listen(_handle);
    _events = box.events.listen(_broadcast);
  }

  /// On [port] of 127.0.0.1; 0, the default, lets the system pick one.
  static Future<FakeBoxServer> start(FakeBox box, {int heartbeatS = 25, int port = 0}) async =>
      FakeBoxServer._(box, await HttpServer.bind(InternetAddress.loopbackIPv4, port), heartbeatS);

  final FakeBox box;
  final HttpServer _server;
  final int heartbeatS;
  late final StreamSubscription<BoxEvent> _events;
  final _sockets = <WebSocket>[];

  /// The `since` of every socket opened, in order (null: none).
  final List<String?> socketSince = [];

  /// The headers of every request, in order.
  final List<HttpHeaders> requestHeaders = [];

  /// The frames the app sent (presence, ack, pong).
  final List<Map<String, Object?>> received = [];

  /// The next calls answer this instead (status, error code, retryable), one each.
  final List<(int, String, bool)> failures = [];

  /// Something in front of the box answers instead of it, as a Cloudflare Access login page: every call is 403 HTML.
  bool loginWall = false;

  /// Access without its app sign-in in front of the box: every call is sent to the login page (302).
  bool loginRedirect = false;

  /// Cloudflare Access with Managed OAuth in front of `/m/v1` (plan D-m), as the owner's account answered it: without a
  /// valid `cf-access-token`, a 401 naming the resource's metadata; the discovery, a dynamic registration, an
  /// authorization that sends the browser back with a code, a token endpoint that checks PKCE S256, refresh tokens that
  /// rotate, a revocation.
  bool access = false;

  /// The Access login refuses (the person cancelled, or is not in the policy): the browser comes back with an error.
  bool accessDenies = false;

  /// How long an Access token lasts, in seconds.
  int accessSeconds = 900;

  /// The access tokens Access accepts now.
  final Set<String> accessTokens = {};

  /// The refresh tokens Access accepts now.
  final Set<String> refreshTokens = {};

  /// The clients registered, by id: their redirect URIs.
  final Map<String, List<String>> accessClients = {};

  /// How many times the token endpoint was asked (a test sees a refresh).
  int tokenCalls = 0;

  final Map<String, ({String challenge, String client, String redirect})> _codes = {};
  var _minted = 0;

  /// Every Access token given ends now (the next call is refused and the app refreshes).
  void expireAccessTokens() => accessTokens.clear();

  /// The `/m/v1` root's origin, where the fake authorization server lives too.
  String get _origin => 'http://127.0.0.1:${_server.port}';

  /// Fields of `GET /meta` changed from the box's own (another `api_version`, a newer `min_app_version`).
  final Map<String, Object?> metaPatch = {};

  /// The next live event is not sent: a lost frame.
  bool loseNext = false;

  /// Nothing more is sent on the sockets, pongs included.
  bool silent = false;

  /// With it, the box's pairing and login (contracts/README.md, "Pairing and signing"): pairing needs no code (1.8), a
  /// challenge works once, a signature is checked with the device's key, and `GET /snapshot` needs a token it gave.
  bool auth = false;

  /// The paired devices: id → public key (SPKI, base64url).
  final Map<String, String> devices = {};

  /// The bodies of `POST /m/v1/pair`, in order.
  final List<Map<String, Object?>> pairRequests = [];

  final Map<String, String> _challenges = {};
  final Map<String, String> _tokens = {};
  final Map<String, DateTime> _tokenEnds = {};
  var _issued = 0;

  /// How long an access token lasts, in seconds (the box's 900); a socket opened with one is closed 4401 at its end,
  /// as the box's heartbeat does.
  int tokenSeconds = 900;

  /// How many socket upgrades were refused for their token (ended, unknown, or none).
  int refusedSockets = 0;

  /// Every access token given ends now, as 15 minutes would.
  void expireTokens() => _tokens.clear();

  /// The device of the request's token while it lasts, or null.
  String? _deviceOf(HttpRequest request) {
    final token = _bearer(request);
    final ends = _tokenEnds[token];
    if (ends != null && !DateTime.now().isBefore(ends)) _tokens.remove(token);
    return _tokens[token];
  }

  /// `https://…/m/v1` of this server.
  Uri get base => Uri.parse('http://127.0.0.1:${_server.port}/m/v1');

  /// Closes every open socket, as a network change would; with [code], as the box closes one (4401: token ended).
  Future<void> dropSockets({int? code, String? reason}) async {
    for (final s in [..._terminals]) {
      unawaited(s.close());
    }
    _terminals.clear();
    for (final s in [..._sockets]) {
      await s.close(code, reason);
    }
    _sockets.clear();
  }

  /// Sends [frame] on every open socket.
  void sendFrame(Map<String, Object?> frame) {
    for (final s in _sockets) {
      s.add(jsonEncode(frame));
    }
  }

  Future<void> close() async {
    await _events.cancel();
    await dropSockets();
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    requestHeaders.add(request.headers);
    final path = request.uri.path;
    if (cors) {
      _corsHeaders(request);
      if (request.method == 'OPTIONS') {
        request.response.statusCode = 204;
        return request.response.close();
      }
    }
    if (box.restarting) return _down(request);
    if (access) {
      if (path.startsWith('/as/') || path.startsWith('/.well-known/')) return _accessRoute(request, path);
      if (path.startsWith('/m/') && !accessTokens.contains(request.headers.value(accessTokenHeader))) {
        request.response.headers.set(
          'www-authenticate',
          'Bearer realm="OAuth", error="invalid_token", error_description="Missing or invalid access token", '
              'resource_metadata="$_origin/.well-known/cloudflare-access-protected-resource/m/v1"',
        );
        return _json(request, 401, {'error': 'invalid_token', 'error_description': 'Missing or invalid access token'});
      }
    }
    if (loginRedirect) {
      request.response
        ..statusCode = 302
        ..headers.set('location', 'https://team.cloudflareaccess.com/cdn-cgi/access/login/web.example.com');
      await request.response.close();
      return;
    }
    if (loginWall) {
      request.response
        ..statusCode = 403
        ..headers.contentType = ContentType.html
        ..write('<html><body>Sign in with Cloudflare Access</body></html>');
      await request.response.close();
      return;
    }
    final terminal = _terminalRoute.firstMatch(path);
    if (terminal != null && WebSocketTransformer.isUpgradeRequest(request)) {
      if (auth && _deviceOf(request) == null) return _error(request, 401, 'token_expired');
      if (!box.snapshot.agents.any((a) => a.agentId == terminal.group(1))) return _error(request, 404, 'no_such_agent');
      await _terminalSocket(request, terminal.group(1)!);
      return;
    }
    if (path == '/m/v1/events/ws' && WebSocketTransformer.isUpgradeRequest(request)) {
      if (auth) {
        final device = _deviceOf(request);
        if (device == null) {
          refusedSockets += 1;
          return _error(request, 401, 'token_expired');
        }
        if (!devices.containsKey(device)) return _error(request, 403, 'device_revoked');
      }
      await _socket(request, ends: auth ? _tokenEnds[_bearer(request)] : null);
      return;
    }
    if (failures.isNotEmpty) {
      final (status, code, retryable) = failures.removeAt(0);
      return _json(request, status, {
        'error': {'code': code, 'message': 'failed on purpose', 'retryable': retryable},
        'server_time': _now,
        'seq': box.snapshot.headSeq.toString(),
      });
    }
    if (_route114.firstMatch(path) case final route?) return _v114(request, route);
    final command = _commandRoute.firstMatch(path);
    if (command != null && (request.method == 'POST' || request.method == 'PATCH' || request.method == 'DELETE')) {
      return _command(request, command);
    }
    final screen = _screenRoute.firstMatch(path);
    if (screen != null && request.method == 'GET') return _screen(request, screen.group(1)!);
    final read = _readRoute.firstMatch(path);
    if (read != null && request.method == 'GET') return _read(request, read);
    if (auth && request.method == 'POST') return _authRoute(request, path);
    switch (path) {
      case '/m/v1/meta':
        return _json(request, 200, {...box.meta.toJson(), ...metaPatch});
      case '/m/v1/snapshot':
        if (auth) {
          final device = _deviceOf(request);
          if (device == null) return _error(request, 401, 'token_expired');
          if (!devices.containsKey(device)) return _error(request, 403, 'device_revoked');
        }
        return _json(request, 200, box.snapshot.toJson());
      case '/m/v1/briefing':
        if (auth) {
          final device = _deviceOf(request);
          if (device == null) return _error(request, 401, 'token_expired');
          if (!devices.containsKey(device)) return _error(request, 403, 'device_revoked');
        }
        Seq? since;
        final rawSince = request.uri.queryParameters['since'];
        if (rawSince != null && rawSince.isNotEmpty) {
          try {
            since = Seq.parse(rawSince);
          } on FormatException {
            return _error(request, 400, 'bad_body', message: 'invalid since seq');
          }
        }
        return _json(request, 200, box.briefing(since: since).toJson());
      default:
        return _json(request, 404, {
          'error': {'code': 'not_found', 'message': 'no route $path', 'retryable': false},
          'server_time': _now,
          'seq': box.snapshot.headSeq.toString(),
        });
    }
  }

  Future<void> _accessRoute(HttpRequest request, String path) async {
    switch (path) {
      case '/.well-known/cloudflare-access-protected-resource/m/v1':
        return _json(request, 200, {
          'resource': '$_origin/m/v1',
          'protected': true,
          'authorization_servers': ['$_origin/as'],
        });
      case '/as/.well-known/oauth-authorization-server':
        return _json(request, 200, {
          'issuer': '$_origin/as',
          'authorization_endpoint': '$_origin/as/authorize',
          'token_endpoint': '$_origin/as/token',
          'registration_endpoint': '$_origin/as/register',
          'revocation_endpoint': '$_origin/as/revoke',
          'response_types_supported': ['code'],
          'grant_types_supported': ['authorization_code', 'refresh_token'],
          'token_endpoint_auth_methods_supported': ['none'],
          'code_challenge_methods_supported': ['S256'],
        });
      case '/as/register':
        final body = jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
        final id = 'client-${accessClients.length + 1}';
        accessClients[id] = [for (final u in body['redirect_uris']! as List<Object?>) u! as String];
        return _json(request, 201, {'client_id': id, ...body});
      case '/as/authorize':
        final q = request.uri.queryParameters;
        final redirect = q['redirect_uri'] ?? '';
        if (!(accessClients[q['client_id']] ?? const []).contains(redirect) || q['code_challenge_method'] != 'S256') {
          return _json(request, 400, {'error': 'invalid_request'});
        }
        final back = Uri.parse(redirect).replace(
          queryParameters: accessDenies
              ? {'error': 'access_denied', 'state': q['state'] ?? ''}
              : {
                  'code': _mint('code', (code) {
                    _codes[code] = (challenge: q['code_challenge']!, client: q['client_id']!, redirect: redirect);
                  }),
                  'state': q['state'] ?? '',
                },
        );
        request.response
          ..statusCode = 302
          ..headers.set('location', back.toString());
        await request.response.close();
        return;
      case '/as/token':
        tokenCalls += 1;
        final form = Uri.splitQueryString(await utf8.decodeStream(request));
        final bool ok;
        if (form['grant_type'] == 'authorization_code') {
          final code = _codes.remove(form['code']);
          final verifier = form['code_verifier'] ?? '';
          final challenge = base64Url.encode(SHA256Digest().process(utf8.encode(verifier))).replaceAll('=', '');
          ok =
              code != null &&
              code.client == form['client_id'] &&
              code.redirect == form['redirect_uri'] &&
              code.challenge == challenge;
        } else if (form['grant_type'] == 'refresh_token') {
          ok = refreshTokens.remove(form['refresh_token']); // rotated: the old one works once
        } else {
          ok = false;
        }
        if (!ok) return _json(request, 400, {'error': 'invalid_grant'});
        return _json(request, 200, {
          'access_token': _mint('oauth:at', accessTokens.add),
          'token_type': 'bearer',
          'expires_in': accessSeconds,
          'refresh_token': _mint('rt', refreshTokens.add),
        });
      case '/as/revoke':
        final form = Uri.splitQueryString(await utf8.decodeStream(request));
        refreshTokens.remove(form['token']);
        accessTokens.remove(form['token']);
        return _json(request, 200, {});
      default:
        return _error(request, 404, 'not_found');
    }
  }

  String _mint(String kind, void Function(String) keep) {
    final value = '$kind-${_minted++}-${Random().nextInt(1 << 32)}';
    keep(value);
    return value;
  }

  /// The request's access token: `Authorization: Bearer`, or the web's subprotocol `bearer.<token>`.
  static String _bearer(HttpRequest request) {
    final header = request.headers.value('authorization');
    if (header != null && header.startsWith('Bearer ')) return header.substring(7);
    final protocols = request.headers.value('sec-websocket-protocol') ?? '';
    for (final p in protocols.split(',')) {
      if (p.trim().startsWith('bearer.')) return p.trim().substring(7);
    }
    return '';
  }

  Future<void> _authRoute(HttpRequest request, String path) async {
    final body = jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
    final envelope = {'server_time': _now, 'seq': box.snapshot.headSeq.toString()};
    switch (path) {
      case '/m/v1/pair':
        // No code (1.8): whatever reaches the box passed Access, or is on the box's own host.
        pairRequests.add(body);
        final id = 'd_${(devices.length + 1).toRadixString(16).padLeft(8, '0')}';
        devices[id] = body['device_public_key']! as String;
        return _json(request, 200, {
          ...envelope,
          'device_id': id,
          'box_id': box.meta.boxId,
          'scopes': ['read'],
        });
      case '/m/v1/auth/challenge':
        final id = body['device_id']! as String;
        if (!devices.containsKey(id)) return _error(request, 403, 'device_revoked');
        final nonce = 'n${(_issued++).toString().padLeft(21, '0')}';
        _challenges[nonce] = id;
        return _json(request, 200, {...envelope, 'nonce': nonce, 'expires_in': 60});
      case '/m/v1/auth/token':
        final id = body['device_id']! as String;
        final nonce = body['nonce']! as String;
        if (_challenges.remove(nonce) != id) return _error(request, 401, 'bad_challenge');
        final key = devices[id];
        if (key == null) return _error(request, 403, 'device_revoked');
        if (!verifyDeviceSignature(key, '$nonce.$id.${box.meta.boxId}', body['signature']! as String)) {
          return _error(request, 403, 'bad_signature');
        }
        final token = 'tok${_issued++}';
        _tokens[token] = id;
        _tokenEnds[token] = DateTime.now().add(Duration(seconds: tokenSeconds));
        return _json(request, 200, {
          ...envelope,
          'access_token': token,
          'expires_in': tokenSeconds,
          'scopes': ['read'],
        });
      default:
        return _error(request, 404, 'not_found');
    }
  }

  Future<void> _error(
    HttpRequest request,
    int status,
    String code, {
    String message = 'refused',
    bool retryable = false,
    Map<String, Object?>? details,
  }) => _json(request, status, {
    'error': {'code': code, 'message': message, 'retryable': retryable, 'details': ?details},
    'server_time': _now,
    'seq': box.snapshot.headSeq.toString(),
  });

  /// The box's time now, on the wire.
  String get _now => const TimestampConverter().toJson(box.meta.serverTime);

  // ---- The commands of 1.3 (contracts/README.md, "Signed commands") ----

  static final _commandRoute = RegExp(
    r'^/m/v1/(sysop/goals|sysop/stop|voice/audio|approvals/([^/]+)|questions/([^/]+)|agents/([^/]+)/(send|summary)|(?<newtab>agents)|agents/(?<tab>[^/]+)/(?<tabact>close|rename|interrupt)|agents/(?<dtab>[^/]+)/dialog/(?<opt>[^/]+)|parked/(?<pin>[^/]+)/wake|parked/(?<ppin>[^/]+)|(?<prune>previews/prune)|previews/(?<pport>[^/]+)/share|previews/(?<rport>[^/]+)|worktrees/(?<wt>[^/]+)/(?<wtact>merge|push|sync|remove|commit|resolve|queued-merge)|repos/(?<repo>[^/]+)/(?<repoact>main|merge-all)|(?<reset>sysop/reset)|(?<config>sysop/config)|(?<boxsettings>box/settings)|(?<transcribe>voice/transcribe))$',
  );
  static final _screenRoute = RegExp(r'^/m/v1/agents/([^/]+)/screen$');

  /// Every command the box was sent, in order, as it checked it (refused ones too).
  final List<FakeCommand> commands = [];

  /// The `GET /agents/{id}/screen` asked for, in order.
  final List<Uri> screenRequests = [];

  /// What the voice service answers a recording (null: it hears [voiceTranscript] and sends it as a goal); anything
  /// but `sent` is its 503.
  VoiceState? voiceAnswer;

  /// The words the fake Whisper hears in any recording.
  String voiceTranscript = 'run the tests here';

  /// How sure the fake Whisper is of [voiceTranscript] in `voice/transcribe` (1.7).
  double voiceConfidence = 0.94;

  /// Whether `voice/transcribe` hints that the words ask for something risky (1.7).
  bool voiceRisky = false;

  /// The signature keys seen (the box keeps them ten minutes to refuse a replay).
  final Set<String> _seenKeys = {};

  Future<void> _command(HttpRequest request, RegExpMatch route) async {
    final bytes = await request
        .fold<BytesBuilder>(BytesBuilder(), (b, chunk) => b..add(chunk))
        .then((b) => b.takeBytes());
    final record = FakeCommand(
      method: request.method,
      path: request.uri.path,
      query: request.uri.queryParameters,
      body: bytes,
      contentType: request.headers.contentType?.mimeType,
      signature: CommandSignature.parse(request.headers.value(signatureHeader)),
    );
    commands.add(record);
    Future<void> refuse(
      int status,
      String code, {
      String? message,
      bool retryable = false,
      Map<String, Object?>? details,
    }) {
      record.refused = code;
      return _error(request, status, code, message: message ?? 'refused', retryable: retryable, details: details);
    }

    final device = await _verify(request, record, bytes, refuse);
    if (device == null) return;
    final signature = record.signature!;

    final Map<String, Object?> body;
    if (route.group(1) == 'voice/audio' ||
        route.namedGroup('transcribe') != null ||
        (bytes.isEmpty && request.method == 'DELETE')) {
      body = const {};
    } else {
      try {
        body = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      } on Object {
        return await refuse(400, 'bad_body');
      }
    }
    String? goalId;
    try {
      final deterministic = _deterministic(request.method, route, body, device, signature, record);
      if (deterministic != null) {
        final refusal = deterministic.refusal;
        if (refusal != null) return await refuse(refusal.$1, refusal.$2);
        return await _json(request, deterministic.status, deterministic.answer!);
      }
      switch (route.group(1)!) {
        case 'sysop/goals':
          final text = body['text'];
          if (text is! String) return await refuse(400, 'bad_body');
          goalId = box.sendGoal(text, targetAgentId: body['agent_hint'] as String?, deviceId: device).goalId;
        case 'sysop/stop':
          box.stop(deviceId: device);
        case 'voice/audio':
          return await _voice(request, record, bytes, device);
        case final r when r.startsWith('approvals/'):
          final id = Uri.decodeComponent(route.group(2)!);
          final allow = switch (body['decision']) {
            'allow' => true,
            'cancel' => false,
            _ => null,
          };
          if (allow == null) return await refuse(400, 'bad_body');
          final held = box.snapshot.pending.approvals.where((a) => a.approvalId == id).firstOrNull;
          if (held == null) return await refuse(409, 'approval_expired');
          if (allow && held.risk == Risk.high && !signature.stepUp) return await refuse(403, 'step_up_required');
          box.decide(id, allow: allow, deviceId: device);
        case final r when r.startsWith('questions/'):
          final id = Uri.decodeComponent(route.group(3)!);
          final answer = body['answer'];
          if (answer is! String || answer.isEmpty) return await refuse(400, 'bad_body');
          if (!box.snapshot.pending.questions.any((q) => q.questionId == id)) {
            return await refuse(409, 'already_decided');
          }
          box.answer(id, text: answer, deviceId: device);
        default:
          final agentId = Uri.decodeComponent(route.group(4)!);
          if (route.group(5) == 'summary') {
            box.requestSummary(agentId);
          } else {
            final mode = body['mode'];
            final text = body['text'];
            if ((mode != 'run' && mode != 'input') || text is! String) return await refuse(400, 'bad_body');
            // 1.14: box paths of uploads, for a line to run
            final attachments = body['attachments'];
            if (attachments != null &&
                (mode != 'run' ||
                    attachments is! List<Object?> ||
                    attachments.isEmpty ||
                    attachments.length > 5 ||
                    !attachments.every(box.uploads.contains))) {
              return await refuse(400, 'bad_body');
            }
            if (box.agent(agentId).state == AgentState.blocked && !signature.stepUp) {
              return await refuse(403, 'step_up_required');
            }
            box.send(agentId, input: mode == 'input', text: text);
          }
      }
    } on FakeBoxRefusal catch (r) {
      return await refuse(
        _statusOf(r.error.code),
        r.error.code,
        message: r.error.message,
        retryable: r.error.retryable,
        details: r.error.details,
      );
    }
    return _json(request, 200, {
      'server_time': _now,
      'seq': box.snapshot.headSeq.toString(),
      'ok': true,
      'goal_id': goalId,
    });
  }

  /// The device that signed [record], its token, signature, time and key checked as the box checks them; null when it
  /// was refused (by [refuse]).
  Future<String?> _verify(
    HttpRequest request,
    FakeCommand record,
    Uint8List bytes,
    Future<void> Function(int status, String code, {String? message}) refuse,
  ) async {
    final signature = record.signature;
    final pathAndQuery = request.uri.hasQuery ? '${request.uri.path}?${request.uri.query}' : request.uri.path;
    final device = _deviceOf(request);
    if (device == null) return _refused(refuse(401, 'token_expired'));
    final key = devices[device];
    if (key == null) return _refused(refuse(403, 'device_revoked'));
    if (signature == null) return _refused(refuse(403, 'bad_signature', message: 'no X-SB-Signature'));
    final now = box.meta.serverTime.millisecondsSinceEpoch ~/ 1000;
    if ((signature.ts - now).abs() > 60) {
      return _refused(refuse(401, 'stale_signature', message: 'ts too far from the box clock'));
    }
    final text = CommandSigner.signedText(
      method: request.method,
      pathAndQuery: pathAndQuery,
      body: bytes,
      key: signature.key,
      ts: signature.ts,
      deviceId: device,
      boxId: box.meta.boxId,
    );
    if (!verifyDeviceSignature(key, text, signature.signature)) return _refused(refuse(403, 'bad_signature'));
    if (!_seenKeys.add(signature.key)) return _refused(refuse(409, 'idempotency_conflict'));
    record.deviceId = device;
    return device;
  }

  static Future<String?> _refused(Future<void> answered) => answered.then((_) => null);

  /// The commands of 1.7, 1.9 and 1.10: null when [route] is not one of them.
  _Deterministic? _deterministic(
    String method,
    RegExpMatch route,
    Map<String, Object?> body,
    String device,
    CommandSignature signature,
    FakeCommand record,
  ) {
    Map<String, Object?> envelope() => {'server_time': _now, 'seq': box.snapshot.headSeq.toString()};
    Map<String, Object?> ack() => {...envelope(), 'ok': true, 'goal_id': null};
    String? id(String name) => route.namedGroup(name) == null ? null : Uri.decodeComponent(route.namedGroup(name)!);
    if (route.namedGroup('newtab') != null) {
      final kind = body['kind'];
      if (kind is! String) return _Deterministic.refused(400, 'bad_body');
      // new_folder (1.18): {git_init: bool}, nothing else
      final newFolder = body['new_folder'];
      if (newFolder != null &&
          (newFolder is! Map<String, Object?> ||
              newFolder.keys.any((k) => k != 'git_init') ||
              newFolder['git_init'] is! bool)) {
        return _Deterministic.refused(400, 'bad_body');
      }
      final a = box.createAgent(
        kind: kind,
        cwd: body['cwd'] as String?,
        title: body['title'] as String?,
        worktreeChoice: body['worktree_choice'] as String?,
        resume: body['resume'] as String?,
        newFolder: newFolder == null ? null : NewFolderRequest.fromJson(newFolder as Map<String, Object?>),
      );
      return _Deterministic.answered({...envelope(), 'ok': true, 'agent_id': a.agentId, 'goal_id': null}, status: 201);
    }
    if (id('tab') case final tab?) {
      switch (route.namedGroup('tabact')) {
        case 'close':
          final dropPin = body['drop_pin'];
          final park = body['park'];
          if ((dropPin != null && dropPin is! bool) || (park != null && park is! bool)) {
            return _Deterministic.refused(400, 'bad_body');
          }
          box.closeAgent(tab, dropPin: dropPin as bool?, park: park as bool?);
        case 'rename':
          final title = body['title'];
          if (title is! String) return _Deterministic.refused(400, 'bad_body');
          box.renameAgent(tab, title);
        default:
          box.interruptAgent(tab);
      }
      return _Deterministic.answered(ack());
    }
    if (id('dtab') case final tab?) {
      final dialogId = body['dialog_id'];
      if (dialogId is! String) return _Deterministic.refused(400, 'bad_body');
      if (!signature.stepUp) return _Deterministic.refused(403, 'step_up_required');
      box.respondDialog(tab, id('opt')!, dialogId: dialogId, deviceId: device);
      return _Deterministic.answered(ack());
    }
    if (id('pin') case final pin?) {
      final woken = box.wakeParked(pin, worktreeChoice: body['worktree_choice'] as String?);
      return _Deterministic.answered({
        ...envelope(),
        'ok': true,
        'agent_id': woken.agent.agentId,
        'already_live': woken.alreadyLive,
        'goal_id': null,
      });
    }
    if (id('ppin') case final pin?) {
      if (method == 'PATCH') {
        final title = body['title'];
        if (title is! String) return _Deterministic.refused(400, 'bad_body');
        box.renameParked(pin, title);
        return _Deterministic.answered(ack());
      }
      if (method == 'DELETE') {
        if (body['confirm'] != true) return _Deterministic.refused(400, 'confirm_required');
        box.forgetParked(pin);
        return _Deterministic.answered(ack());
      }
      return _Deterministic.refused(404, 'not_found');
    }
    if (route.namedGroup('boxsettings') != null) {
      if (method != 'PATCH') return _Deterministic.refused(404, 'not_found');
      const fields = {'agent_language', 'ui_language', 'default_agent', 'worktree_mode'};
      if (body.isEmpty || !body.keys.every(fields.contains)) return _Deterministic.refused(400, 'bad_body');
      final UpdateBoxSettingsRequest request;
      try {
        request = UpdateBoxSettingsRequest.fromJson(body);
      } on Object {
        return _Deterministic.refused(400, 'bad_body');
      }
      return _Deterministic.answered(box.updateBoxSettings(request).toJson());
    }
    if (route.namedGroup('prune') != null) {
      if (method != 'POST') return _Deterministic.refused(404, 'not_found');
      return _Deterministic.answered(box.prunePreviews().toJson());
    }
    if (id('pport') case final rawPort?) {
      if (method != 'POST') return _Deterministic.refused(404, 'not_found');
      final port = int.tryParse(rawPort);
      if (port == null) return _Deterministic.refused(400, 'bad_port');
      return _Deterministic.answered(box.sharePreview(port).toJson());
    }
    if (id('rport') case final rawPort?) {
      if (method != 'DELETE') return _Deterministic.refused(404, 'not_found');
      final port = int.tryParse(rawPort);
      if (port == null) return _Deterministic.refused(400, 'bad_port');
      final confirm = body['confirm'];
      if (confirm != null && confirm != true) return _Deterministic.refused(400, 'bad_body');
      return _Deterministic.answered(box.removePreview(port, confirm: confirm == true).toJson());
    }
    if (id('wt') case final wt?) {
      switch (route.namedGroup('wtact')) {
        case 'push':
          return _Deterministic.answered(box.pushWorktree(wt).toJson());
        case 'sync':
          final rebase = body['rebase'];
          if (rebase != null && rebase is! bool) return _Deterministic.refused(400, 'bad_body');
          return _Deterministic.answered(box.syncWorktree(wt, rebase: rebase == true).toJson());
        case 'remove':
          final force = body['force'];
          if (body['confirm'] != true || (force != null && force is! bool)) {
            return _Deterministic.refused(400, 'bad_body');
          }
          box.removeWorktree(wt, force: force == true);
          return _Deterministic.answered(ack());
        case 'commit':
          if (method != 'POST') return _Deterministic.refused(404, 'not_found');
          final rawThen = body['then_merge'];
          if (rawThen != null && rawThen is! Map<String, Object?>) return _Deterministic.refused(400, 'bad_body');
          final thenMap = rawThen as Map<String, Object?>?;
          final squash = thenMap?['squash'];
          final clean = thenMap?['clean'];
          if ((squash != null && squash is! bool) || (clean != null && clean is! bool)) {
            return _Deterministic.refused(400, 'bad_body');
          }
          return _Deterministic.answered(
            box.commitWorktree(wt, thenMerge: thenMap != null, squash: squash as bool?, clean: clean as bool?).toJson(),
          );
        case 'resolve':
          if (method != 'POST') return _Deterministic.refused(404, 'not_found');
          return _Deterministic.answered(box.resolveWorktree(wt).toJson());
        case 'queued-merge':
          if (method != 'DELETE') return _Deterministic.refused(404, 'not_found');
          return _Deterministic.answered(box.cancelQueuedMerge(wt).toJson());
      }
      final r = box.mergeWorktree(wt, squash: body['squash'] as bool?, clean: body['clean'] as bool?);
      return _Deterministic.answered({
        ...envelope(),
        'ok': r.ok,
        'merged': r.merged,
        'conflict': r.conflict,
        'files': r.files,
        'message': r.message,
      });
    }
    if (id('repo') case final repo?) {
      if (method != 'POST') return _Deterministic.refused(404, 'not_found');
      if (route.namedGroup('repoact') == 'main') {
        final rawAction = body['action'];
        final action = switch (rawAction) {
          'commit' => RepoMainAction.commit,
          'verify' => RepoMainAction.verify,
          'verify_and_push' => RepoMainAction.verifyAndPush,
          'push' => RepoMainAction.push,
          'fix_push' => RepoMainAction.fixPush,
          'undo_merge' => RepoMainAction.undoMerge,
          _ => null,
        };
        if (action == null) return _Deterministic.refused(400, 'bad_body');
        final confirm = body['confirm'];
        if (action.destructive && confirm != true) return _Deterministic.refused(400, 'confirm_required');
        if (confirm != null && confirm != true) return _Deterministic.refused(400, 'bad_body');
        final started = box.repoMainAction(repo, action, confirm: confirm as bool?);
        return _Deterministic.answered(started != null ? started.toJson() : ack());
      }
      final squash = body['squash'];
      final clean = body['clean'];
      if ((squash != null && squash is! bool) || (clean != null && clean is! bool)) {
        return _Deterministic.refused(400, 'bad_body');
      }
      if (body['confirm'] != true) return _Deterministic.refused(400, 'confirm_required');
      return _Deterministic.answered(
        box.mergeAllWorktrees(repo, squash: squash as bool?, clean: clean as bool?).toJson(),
      );
    }
    if (route.namedGroup('reset') != null) {
      box.resetSysop();
      return _Deterministic.answered(ack());
    }
    if (route.namedGroup('config') != null) {
      const fields = {'autonomy', 'brain', 'model', 'countdown', 'autoname', 'autocontext', 'summaries'};
      if (body.isEmpty || !body.keys.every(fields.contains)) return _Deterministic.refused(400, 'bad_body');
      if (body.keys.any((k) => k != 'autonomy')) {
        final UpdateSysopConfigRequest request;
        try {
          request = UpdateSysopConfigRequest.fromJson(body);
        } on Object {
          return _Deterministic.refused(400, 'bad_body');
        }
        if (body.containsKey('autonomy') && request.autonomy == null) return _Deterministic.refused(400, 'bad_body');
        box.updateSysopSettings(request);
        return _Deterministic.answered(ack());
      }
      final autonomy = Autonomy.values.where((a) => a != Autonomy.unknown).where((a) {
        final wire = switch (a) {
          Autonomy.confirmAll => 'confirm-all',
          Autonomy.confirmRisky => 'confirm-risky',
          Autonomy.fullAuto => 'full-auto',
          _ => a.name,
        };
        return wire == body['autonomy'];
      }).firstOrNull;
      if (autonomy == null) return _Deterministic.refused(400, 'bad_body');
      box.updateSysopConfig(autonomy);
      return _Deterministic.answered(ack());
    }
    if (route.namedGroup('transcribe') != null) {
      final r = box.transcribeVoice(voiceTranscript, confidence: voiceConfidence, riskyHint: voiceRisky);
      return _Deterministic.answered({
        ...envelope(),
        'ok': r.ok,
        'text': r.text,
        'confidence': r.confidence,
        'risky_hint': r.riskyHint,
        'state': r.state == VoiceTranscribeState.nothingHeard ? 'nothing_heard' : 'transcribed',
        'message': null,
      });
    }
    return null;
  }

  Future<void> _voice(HttpRequest request, FakeCommand record, Uint8List wav, String device) async {
    if (!box.meta.has('voice.box_stt')) {
      record.refused = 'voice_unavailable';
      return _error(request, 503, 'voice_unavailable', message: 'this box has no voice service');
    }
    final isWav =
        wav.length >= 44 && ascii.decode(wav.sublist(0, 4)) == 'RIFF' && ascii.decode(wav.sublist(8, 12)) == 'WAVE';
    if (record.contentType != 'audio/wav' || !isWav) {
      record.refused = 'bad_body';
      return _error(request, 400, 'bad_body', message: 'a WAV recording');
    }
    final answer = voiceAnswer ?? VoiceState.sent;
    if (answer == VoiceState.sent) {
      box.sendVoice(voiceTranscript, agentHint: record.query['agent_hint'], deviceId: device);
    }
    return _json(request, answer == VoiceState.sent ? 200 : 503, {
      'server_time': _now,
      'seq': box.snapshot.headSeq.toString(),
      'ok': answer == VoiceState.sent,
      'state': switch (answer) {
        VoiceState.nothingHeard => 'nothing_heard',
        VoiceState.noListener => 'no_listener',
        VoiceState.busDown => 'bus_down',
        VoiceState.busy => 'busy',
        _ => 'sent',
      },
      'message': answer == VoiceState.sent ? null : 'the voice service said so',
    });
  }

  static int _statusOf(String code) => switch (code) {
    'approval_expired' || 'already_decided' || 'busy_tab' || 'dialog_open' || 'dialog_expired' => 409,
    'folder_exists' => 409,
    'git_init_failed' => 500,
    'push_running' || 'dirty_base' || 'detached_head' || 'no_remote' => 409,
    'dirty_worktree' || 'operation_in_progress' || 'base_missing' || 'unmerged_commits' => 409,
    'no_main_agent' ||
    'no_worktree_agent' ||
    'no_failed_push' ||
    'nothing_to_commit' ||
    'nothing_to_resolve' ||
    'nothing_to_undo' => 409,
    'job_busy' || 'job_not_cancellable' || 'orphan_project' || 'addon_remove_refused' => 409,
    'models_not_installed' || 'model_in_use' || 'box_no_warden' || 'box_busy' || 'automation_failed' => 409,
    'job_lost' || 'unknown_project' || 'unknown_addon' || 'unknown_model' || 'no_context' => 404,
    'scope_denied' || 'step_up_required' => 403,
    'unsupported_media_type' => 415,
    'packages_search_failed' || 'model_search_failed' => 502,
    'outside_root' || 'restricted_path' || 'permission_denied' => 403,
    'not_found' || 'not_shared' => 404,
    'not_text' || 'too_large' => 422,
    'sysop_down' || 'voice_unavailable' || 'unavailable' => 503,
    final c when c.startsWith('no_such_') => 404,
    _ => 400,
  };

  Future<void> _screen(HttpRequest request, String agentId) async {
    screenRequests.add(request.uri);
    if (auth) {
      final device = _deviceOf(request);
      if (device == null) return _error(request, 401, 'token_expired');
      if (!devices.containsKey(device)) return _error(request, 403, 'device_revoked');
    }
    final AgentScreen screen;
    try {
      screen = box.screen(
        Uri.decodeComponent(agentId),
        lines: int.tryParse(request.uri.queryParameters['lines'] ?? '') ?? 80,
      );
    } on FakeBoxRefusal catch (r) {
      return _error(request, 404, r.error.code);
    }
    if (request.uri.queryParameters['since'] == screen.sig) {
      request.response.statusCode = 304;
      await request.response.close();
      return;
    }
    return _json(request, 200, screen.toJson());
  }

  // ---- The reads of 1.9 (04 §4.7) ----

  static final _readRoute = RegExp(
    r'^/m/v1/(?:files/(?<file>stat|list|read|raw)|(?<previews>previews)|(?<usage>usage)|(?<boxsettings>box/settings)|worktrees/(?<wt>[^/]+?)(?<diff>/diff)?)$',
  );

  /// The 1.9 reads asked for, in order.
  final List<Uri> readRequests = [];

  Future<void> _read(HttpRequest request, RegExpMatch route) async {
    readRequests.add(request.uri);
    if (auth) {
      final device = _deviceOf(request);
      if (device == null) return _error(request, 401, 'token_expired');
      if (!devices.containsKey(device)) return _error(request, 403, 'device_revoked');
    }
    final q = request.uri.queryParameters;
    try {
      if (route.namedGroup('file') case final what?) {
        final path = q['path'] ?? '';
        switch (what) {
          case 'stat':
            return await _json(request, 200, box.fileStat(path, cwd: q['cwd']).toJson());
          case 'list':
            return await _json(request, 200, box.fileList(path).toJson());
          case 'read':
            return await _json(request, 200, box.fileRead(path, max: int.tryParse(q['max'] ?? '')).toJson());
        }
        final raw = box.fileRaw(path);
        request.response
          ..statusCode = 200
          ..headers.set('content-type', raw.mime)
          ..headers.set('x-content-type-options', 'nosniff')
          ..headers.set('cache-control', 'no-store')
          ..headers.set('content-security-policy', "sandbox; default-src 'none'")
          ..contentLength = raw.bytes.length
          ..add(raw.bytes);
        return await request.response.close();
      }
      if (route.namedGroup('previews') != null) return await _json(request, 200, box.previews().toJson());
      if (route.namedGroup('boxsettings') != null) return await _json(request, 200, box.boxSettings().toJson());
      if (route.namedGroup('usage') != null) {
        final period = switch (q['period']) {
          '24h' => UsagePeriod.day,
          null || '7d' => UsagePeriod.week,
          '30d' => UsagePeriod.month,
          'all' => UsagePeriod.all,
          _ => null,
        };
        if (period == null) return await _error(request, 400, 'bad_request', message: 'period is 24h, 7d, 30d or all');
        return await _json(request, 200, box.usage(period: period).toJson());
      }
      final wt = Uri.decodeComponent(route.namedGroup('wt')!);
      if (route.namedGroup('diff') != null) {
        return await _json(request, 200, box.worktreeDiff(wt, file: q['file']).toJson());
      }
      return await _json(request, 200, box.worktreeDetail(wt).toJson());
    } on FakeBoxRefusal catch (r) {
      return _error(request, _statusOf(r.error.code), r.error.code, message: r.error.message);
    }
  }

  Future<void> _socket(HttpRequest request, {DateTime? ends}) async {
    final since = request.uri.queryParameters['since'];
    socketSince.add(since);
    final socket = await WebSocketTransformer.upgrade(request, protocolSelector: _protocolOf);
    _sockets.add(socket);
    final ending = ends == null
        ? null
        : Timer(ends.difference(DateTime.now()), () => unawaited(socket.close(4401, 'token_expired')));
    socket.listen(
      (message) {
        final frame = jsonDecode(message as String) as Map<String, Object?>;
        received.add(frame);
        if (frame['type'] == 'ping' && !silent) socket.add(jsonEncode({'type': 'pong'}));
      },
      onDone: () {
        ending?.cancel();
        _sockets.remove(socket);
      },
    );
    final head = box.snapshot.headSeq;
    socket.add(
      jsonEncode({
        'type': 'hello',
        'head_seq': head.toString(),
        'epoch': head.epoch,
        'server_time': _now,
        'heartbeat_s': heartbeatS,
      }),
    );
    if (since == null) return;
    final from = Seq.parse(since);
    final missed = box.journalSince(from);
    if (missed == null) {
      socket.add(jsonEncode({'type': 'reset', 'reason': from.epoch == head.epoch ? 'too_old' : 'new_epoch'}));
      return;
    }
    for (final e in missed) {
      socket.add(jsonEncode(e.toJson()));
    }
  }

  // ---- 1.14 (04 §4.11): the sysop's settings and activity, the repositories' context, uploads, box administration ----

  static final _route114 = RegExp(
    r'^/m/v1/(?:sysop/(?<events>events)|sysop/automations(?:/(?<auto>[^/]+))?|sysop/notes(?:/(?<note>[^/]+))?|repos/(?<crepo>[^/]+)/context(?<rewrite>/rewrite)?|(?<uploads>uploads)|jobs(?:/(?<job>[^/]+)(?<cancel>/cancel)?)?|box/(?<restart>restart)|stacks(?:/(?<stackact>project|gc))?|packages(?:/(?<pkg>[^/]+))?|addons(?:/(?<addon>[^/]+))?|models(?:/(?<model>[^/]+))?)$',
  );

  /// Whether this device has `box.admin` (given at pairing, unless the owner took it): without it, every administration
  /// call is `403 scope_denied`.
  bool adminScope = true;

  /// The 1.14 routes: reads with the token, writes signed, the administration's with `box.admin` and step-up always,
  /// and every destructive one refused without `confirm: true`, as the box refuses it.
  Future<void> _v114(HttpRequest request, RegExpMatch route) async {
    String? id(String name) => route.namedGroup(name) == null ? null : Uri.decodeComponent(route.namedGroup(name)!);
    final admin =
        route.namedGroup('job') != null ||
        route.namedGroup('restart') != null ||
        route.namedGroup('addon') != null ||
        _isAdminList(request.uri.path) ||
        route.namedGroup('stackact') != null ||
        route.namedGroup('pkg') != null ||
        route.namedGroup('model') != null;
    if (request.method == 'GET') return _read114(request, route, id, admin: admin);

    final bytes = await request
        .fold<BytesBuilder>(BytesBuilder(), (b, chunk) => b..add(chunk))
        .then((b) => b.takeBytes());
    final signature = CommandSignature.parse(request.headers.value(signatureHeader));
    final record = FakeCommand(
      method: request.method,
      path: request.uri.path,
      query: request.uri.queryParameters,
      body: bytes,
      contentType: request.headers.contentType?.mimeType,
      signature: signature,
    );
    commands.add(record);
    Future<void> refuse(int status, String code, {String? message, Map<String, Object?>? details}) {
      record.refused = code;
      return _error(request, status, code, message: message ?? 'refused', details: details);
    }

    final device = await _verify(request, record, bytes, refuse);
    if (device == null) return;
    if (admin && !adminScope) return refuse(403, 'scope_denied', message: 'box.admin was not allowed at pairing');
    if (admin && !record.signature!.stepUp) return refuse(403, 'step_up_required');
    Map<String, Object?> envelope() => {'server_time': _now, 'seq': box.snapshot.headSeq.toString()};
    Map<String, Object?> ack() => {...envelope(), 'ok': true, 'goal_id': null};
    try {
      if (route.namedGroup('uploads') != null) {
        if (request.method != 'POST') return await refuse(404, 'not_found');
        return await _json(
          request,
          200,
          box
              .upload(bytes, mime: record.contentType ?? '', filename: request.headers.value(uploadFilenameHeader))
              .toJson(),
        );
      }
      final Map<String, Object?> body;
      try {
        body = bytes.isEmpty ? const {} : jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      } on Object {
        return await refuse(400, 'bad_body');
      }
      final confirm = body['confirm'] == true;
      if (body.containsKey('confirm') && body['confirm'] is! bool) return await refuse(400, 'bad_body');
      T? parse<T>(T Function(Map<String, Object?>) read) {
        try {
          return read(body);
        } on Object {
          return null;
        }
      }

      Future<void> job(JobResponse? r, {int status = 202}) =>
          _json(request, r == null ? 200 : status, r == null ? ack() : r.toJson());

      if (id('auto') case final automation?) {
        final r = parse(AutomationActionRequest.fromJson);
        if (r == null || r.action == AutomationAction.unknown) return await refuse(400, 'bad_body');
        box.automationAction(automation, r.action, confirm: confirm);
        return await _json(request, 200, ack());
      }
      if (id('note') case final note?) {
        if (request.method != 'DELETE') return await refuse(404, 'not_found');
        box.deleteSysopNote(note, confirm: confirm);
        return await _json(request, 200, ack());
      }
      if (id('crepo') case final repo?) {
        if (route.namedGroup('rewrite') == null) return await refuse(404, 'not_found');
        box.rewriteRepoContext(repo);
        return await _json(request, 202, ack());
      }
      if (id('job') case final job?) {
        if (route.namedGroup('cancel') == null) return await refuse(404, 'not_found');
        return await _json(request, 200, box.cancelJob(job, confirm: confirm).toJson());
      }
      if (route.namedGroup('restart') != null) {
        final r = box.restartBox(confirm: confirm);
        // It answers first, then goes: the sockets drop when the box does.
        Timer(box.restartDelay, () => unawaited(dropSockets()));
        return await job(r);
      }
      switch (route.namedGroup('stackact')) {
        case 'project':
          final r = parse(StackProjectRequest.fromJson);
          if (r == null || r.action == StackProjectAction.unknown) return await refuse(400, 'bad_body');
          return await job(box.stackProject(r.path, r.action));
        case 'gc':
          return await job(box.stackGc(confirm: confirm));
      }
      if (id('pkg') case final name?) {
        final r = parse(PackageActionRequest.fromJson);
        if (r == null || r.action == PackageAction.unknown) return await refuse(400, 'bad_body');
        return await job(box.packageAction(name, r.action, confirm: confirm));
      }
      if (id('addon') case final name?) {
        final r = parse(AddonActionRequest.fromJson);
        if (r == null || r.action == AddonAction.unknown) return await refuse(400, 'bad_body');
        return await job(box.addonAction(name, r.action));
      }
      switch (id('model')) {
        case 'add':
          final r = parse(ModelAddRequest.fromJson);
          if (r == null) return await refuse(400, 'bad_model_ref');
          return await job(box.addModel(r.ref, name: r.name));
        case 'engine':
          final r = parse(ModelEngineRequest.fromJson);
          if (r == null || r.action == ModelEngineAction.unknown) return await refuse(400, 'bad_body');
          return await job(box.modelEngine(r.action, backend: r.backend, confirm: confirm));
        case final model?:
          final r = parse(ModelActionRequest.fromJson);
          if (r == null || r.action == ModelAction.unknown) return await refuse(400, 'bad_body');
          return await job(box.modelAction(model, r.action, confirm: confirm));
      }
      return await refuse(404, 'not_found');
    } on FakeBoxRefusal catch (r) {
      final code = r.error.code;
      final status = code == 'too_large' ? 413 : _statusOf(code);
      return refuse(status, code, message: r.error.message, details: r.error.details);
    }
  }

  /// `GET /stacks`, `/packages`, `/addons`, `/models` (and their searches): the administration's lists.
  static bool _isAdminList(String path) =>
      RegExp(r'^/m/v1/(stacks|packages|packages/search|addons|models|models/search|jobs)$').hasMatch(path);

  Future<void> _read114(
    HttpRequest request,
    RegExpMatch route,
    String? Function(String) id, {
    required bool admin,
  }) async {
    readRequests.add(request.uri);
    final device = _deviceOf(request);
    if (auth && device == null) return _error(request, 401, 'token_expired');
    if (auth && !devices.containsKey(device)) return _error(request, 403, 'device_revoked');
    if (admin && !adminScope) return _error(request, 403, 'scope_denied', message: 'box.admin was not allowed');
    final q = request.uri.queryParameters;
    try {
      final Object answer;
      if (route.namedGroup('events') != null) {
        final since = q['since'] == null ? null : DateTime.tryParse(q['since']!);
        answer = box.sysopEvents(repo: q['repo'], since: since).toJson();
      } else if (route.namedGroup('auto') == null && request.uri.path.endsWith('/automations')) {
        answer = box.automations().toJson();
      } else if (route.namedGroup('note') == null && request.uri.path.endsWith('/notes')) {
        answer = box.sysopNotes().toJson();
      } else if (id('crepo') case final repo? when route.namedGroup('rewrite') == null) {
        answer = box.repoContext(repo).toJson();
      } else if (id('job') case final job? when route.namedGroup('cancel') == null) {
        answer = box.job(job).toJson();
      } else {
        answer = switch (request.uri.path.substring('/m/v1/'.length)) {
          'jobs' => box.jobs().toJson(),
          'stacks' => box.stacks().toJson(),
          'packages' => box.packages().toJson(),
          'packages/search' => box.searchPackages(q['q'] ?? '').toJson(),
          'addons' => box.addons().toJson(),
          'models' => box.models().toJson(),
          'models/search' => box.searchModels(q['q'] ?? '').toJson(),
          _ => throw FakeBoxRefusal('not_found', 'no route ${request.uri.path}'),
        };
      }
      return await _json(request, 200, answer);
    } on FakeBoxRefusal catch (r) {
      return _error(request, _statusOf(r.error.code), r.error.code, message: r.error.message);
    }
  }

  /// Answer the web app's requests from another origin (the shots: the web build on its own port).
  bool cors = false;

  void _corsHeaders(HttpRequest request) {
    final h = request.response.headers
      ..set('access-control-allow-origin', request.headers.value('origin') ?? '*')
      ..set('access-control-allow-methods', 'GET, POST, PATCH, PUT, DELETE, OPTIONS')
      ..set(
        'access-control-expose-headers',
        'content-security-policy, content-type, retry-after, www-authenticate, x-content-type-options',
      )
      ..set('access-control-max-age', '600');
    final asked = request.headers.value('access-control-request-headers');
    if (asked != null) h.set('access-control-allow-headers', asked);
  }

  /// The box is restarting: whatever is in front of it answers, not the box (a 502 page, no JSON), and no socket opens.
  Future<void> _down(HttpRequest request) async {
    request.response
      ..statusCode = 502
      ..headers.contentType = ContentType.html
      ..write('<html><body>502 Bad Gateway: the origin is restarting</body></html>');
    await request.response.close();
  }

  /// The subprotocol the box chooses, as `mobile-events.mjs` does: `swarmbox.v1` when offered (a browser refuses an
  /// upgrade that names none of those it offered).
  static String _protocolOf(List<String> offered) =>
      offered.contains('swarmbox.v1') ? 'swarmbox.v1' : (throw const WebSocketException('no swarmbox.v1'));

  static final _terminalRoute = RegExp(r'^/m/v1/agents/([^/]+)/terminal/ws$');

  /// The size the next terminal socket's replay says (the fake box holds no PTY).
  (int, int) terminalSize = (80, 24);

  /// The terminal sockets open now.
  int get terminalSockets => _terminals.length;
  final _terminals = <WebSocket>{};

  /// `WS /agents/{id}/terminal/ws` (1.13): hello, a replay of the tab's [DemoTerminal] at [terminalSize], its updates as
  /// the box changes, pong to a ping; closed 4404 when the tab is gone.
  Future<void> _terminalSocket(HttpRequest request, String agentId) async {
    final socket = await WebSocketTransformer.upgrade(request, protocolSelector: _protocolOf);
    _terminals.add(socket);
    final term = DemoTerminal(box, agentId);
    final changes = box.events.listen((_) {
      if (!box.snapshot.agents.any((a) => a.agentId == agentId)) {
        unawaited(socket.close(4404, 'tab_closed'));
        return;
      }
      final bytes = term.update(cols: terminalSize.$1);
      if (bytes != null) socket.add(utf8.encode(bytes));
    });
    socket.listen(
      (message) {
        if (message is! String) return;
        final frame = jsonDecode(message) as Map<String, Object?>;
        received.add(frame);
        if (frame['type'] == 'ping') socket.add(jsonEncode({'type': 'pong'}));
      },
      onDone: () {
        unawaited(changes.cancel());
        _terminals.remove(socket);
      },
    );
    socket
      ..add(jsonEncode({'type': 'hello', 'agent_id': agentId, 'heartbeat_s': heartbeatS}))
      ..add(jsonEncode({'type': 'replay', 'cols': terminalSize.$1, 'rows': terminalSize.$2}))
      ..add(utf8.encode(term.replay(cols: terminalSize.$1)));
  }

  void _broadcast(BoxEvent event) {
    if (silent) return;
    if (loseNext) {
      loseNext = false;
      return;
    }
    for (final s in _sockets) {
      s.add(jsonEncode(event.toJson()));
    }
  }

  static Future<void> _json(HttpRequest request, int status, Object body) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  }
}

/// A command [FakeBoxServer] was sent: what it was and what the box made of it.
final class FakeCommand {
  FakeCommand({
    this.method = 'POST',
    required this.path,
    required this.query,
    required this.body,
    required this.contentType,
    this.signature,
  });

  final String method;
  final String path;
  final Map<String, String> query;
  final Uint8List body;
  final String? contentType;

  /// Its `X-SB-Signature`, read; null when it had none or not the contract's shape.
  final CommandSignature? signature;

  /// The device that signed it, once its signature checked out.
  String? deviceId;

  /// The error code it was refused with; null when the box took it.
  String? refused;

  /// The body as JSON (not for a recording).
  Map<String, Object?> get json => jsonDecode(utf8.decode(body)) as Map<String, Object?>;
}

/// What a command of 1.7 answers: a body, or a refusal.
final class _Deterministic {
  _Deterministic.answered(this.answer, {this.status = 200}) : refusal = null;
  _Deterministic.refused(int status, String code) : answer = null, status = status, refusal = (status, code);

  final Map<String, Object?>? answer;
  final int status;
  final (int, String)? refusal;
}
