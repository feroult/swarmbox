import 'dart:async';
import 'dart:typed_data';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_api.dart';
import 'command_signer.dart';
import 'device_key.dart';
import 'errors.dart';

/// A paired device's way into its box: what it keeps after pairing.
final class Pairing {
  const Pairing({
    required this.base,
    required this.boxId,
    required this.deviceId,
    required this.key,
    required this.name,
  });

  /// `https://<host>/m/v1`.
  final Uri base;
  final String boxId;
  final String deviceId;
  final DeviceKey key;

  /// What the screens call the box.
  final String name;
}

/// Pairs a device with a box: a new key, with the code once (06 §6.2), or without one through the box's Access login
/// (plan D-n; the box answers `code_needed` otherwise).
Future<Pairing> pairDevice(
  Uri base, {
  String? code,
  required String deviceName,
  required String platform,
  DeviceKey? key,
  HeadersProvider? gate,
  BoxApi Function(Uri base)? api,
}) async {
  final device = key ?? DeviceKey.generate();
  final client = api?.call(base) ?? BoxApi(base, headers: gate);
  try {
    // The pairing first: a box that pairs through Access without a code (plan D-n) may have nothing open before it.
    final paired = await client.pair(
      PairRequest(code: code, devicePublicKey: device.publicKeySpki, deviceName: deviceName, platform: platform),
    );
    // The box's name; a meta that fails now does not undo a pairing that was made (its code is used).
    final name = await client.meta().then((m) => m.name, onError: (Object _) => base.host);
    return Pairing(base: base, boxId: paired.boxId, deviceId: paired.deviceId, key: device, name: name);
  } finally {
    client.close();
  }
}

/// The paired device's calls (06 §6.3): it logs in by signing a challenge, holds the access token in memory, and logs in
/// again when the box says the token ended. A refused device (`device_revoked`) is the box's answer, for the app to say.
///
/// [gate] gives the headers of what is in front of the box (Access's `cf-access-token`, plan D-m) for every call.
class BoxSession {
  BoxSession(this.pairing, {BoxApi? api, HeadersProvider? gate})
    : _gate = gate ?? (() => const {}),
      api = api ?? BoxApi(pairing.base, headers: gate) {
    _authed = BoxApi(
      pairing.base,
      time: this.api.time,
      headers: () async => {...await _gate(), if (_token != null) 'Authorization': 'Bearer $_token'},
    );
  }

  final HeadersProvider _gate;

  final Pairing pairing;

  /// The calls without a token (meta, the login).
  final BoxApi api;
  late final BoxApi _authed;
  String? _token;
  Future<void>? _login;

  /// The access token now, if logged in.
  String? get token => _token;

  /// Logs in (once at a time): a challenge, signed, for a token.
  Future<void> login() => _login ??= () async {
    try {
      final challenge = await api.challenge(pairing.deviceId);
      final signature = pairing.key.sign(challenge.message(deviceId: pairing.deviceId, boxId: pairing.boxId));
      final token = await api.token(
        AuthTokenRequest(deviceId: pairing.deviceId, nonce: challenge.nonce, signature: signature),
      );
      _token = token.accessToken;
    } finally {
      _login = null;
    }
  }();

  /// `GET /snapshot`, logged in (again when the token ended).
  Future<Snapshot> snapshot() => _withToken(_authed.snapshot);

  /// `GET /agents/{id}/screen` (1.3): the redacted screen; null when unchanged since [since] (304).
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) =>
      _withToken(() => _authed.screen(agentId, lines: lines, since: since));

  /// `POST /sysop/goals`: a goal in words, [agentHint] the pointed agent. While a goal runs, it steers it.
  Future<CommandAck> sendGoal(String text, {String? agentHint}) =>
      _command('sysop/goals', GoalRequest(text: text, agentHint: agentHint).toJson());

  /// `POST /sysop/stop`: ends the sysop's turn at once.
  Future<CommandAck> stop() => _command('sysop/stop', const {});

  /// `POST /approvals/{id}`: allow or cancel the held action. [stepUp]: the person passed the step-up (needed to allow
  /// a `high` risk).
  Future<CommandAck> decide(String approvalId, {required bool allow, bool stepUp = false}) => _command(
    'approvals/${Uri.encodeComponent(approvalId)}',
    DecisionRequest(decision: allow ? 'allow' : 'cancel').toJson(),
    stepUp: stepUp,
  );

  /// `POST /questions/{id}`: the sysop's question answered, in words or by an option's text.
  Future<CommandAck> answer(String questionId, String text) =>
      _command('questions/${Uri.encodeComponent(questionId)}', AnswerRequest(answer: text).toJson());

  /// `POST /agents/{id}/send`: straight to a tab, as a line to run or as keys (its own dialog). [stepUp]: needed into
  /// a `blocked` agent.
  Future<CommandAck> send(String agentId, SendMode mode, String text, {bool stepUp = false}) => _command(
    'agents/${Uri.encodeComponent(agentId)}/send',
    SendRequest(mode: mode.name, text: text).toJson(),
    stepUp: stepUp,
  );

  /// `PUT /agents/{id}/size` (1.4): the tab's PTY at [cols] × [rows], this device its active one, for 60 s; sent again
  /// to keep it (and when the size changes).
  Future<CommandAck> holdSize(String agentId, int cols, int rows) => _command(
    'agents/${Uri.encodeComponent(agentId)}/size',
    SizeRequest(cols: cols, rows: rows).toJson(),
    method: 'PUT',
  );

  /// `DELETE /agents/{id}/size` (1.4): the size given back, at once.
  Future<CommandAck> releaseSize(String agentId) =>
      _command('agents/${Uri.encodeComponent(agentId)}/size', null, method: 'DELETE');

  /// `POST /agents/{id}/summary`: the sysop's summary of a tab, now; it comes as the agent's update.
  Future<CommandAck> requestSummary(String agentId) =>
      _command('agents/${Uri.encodeComponent(agentId)}/summary', const {});

  /// `POST /voice/audio`: a recording (WAV, 16 kHz mono 16-bit) for the sysop, [agentHint] the pointed agent.
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint}) =>
      _signedCall((sign) => _authed.voice(wav, agentHint: agentHint, sign: sign));

  /// Signs with the device key in the box's time (the skew its last answer showed).
  late final CommandSigner _signer = CommandSigner(
    key: pairing.key,
    deviceId: pairing.deviceId,
    boxId: pairing.boxId,
    now: api.time.now,
  );

  Future<CommandAck> _command(String path, Map<String, Object?>? body, {bool stepUp = false, String method = 'POST'}) =>
      _signedCall((sign) => _authed.command(path, body, sign, method: method), stepUp: stepUp);

  /// A signed command, sent again only when the box surely did not apply it: a new login after an ended token, or once
  /// more with a fresh ts after `stale_signature` (the box's clock, learned from that answer). Each try has a new key.
  Future<T> _signedCall<T>(Future<T> Function(CommandSigning sign) call, {bool stepUp = false}) {
    String sign(String method, String pathAndQuery, Uint8List body) =>
        _signer.sign(method: method, pathAndQuery: pathAndQuery, body: body, stepUp: stepUp);
    Future<T> once() async {
      try {
        return await call(sign);
      } on BoxApiException catch (e) {
        if (e.error.code != 'stale_signature') rethrow;
        return call(sign);
      }
    }

    return _withToken(once);
  }

  Future<T> _withToken<T>(Future<T> Function() call) async {
    if (_token == null) await login();
    try {
      return await call();
    } on BoxApiException catch (e) {
      // Only an ended token is worth a new login: a stale signature is a 401 too, and the caller's to handle.
      if (e.status != 401 || e.error.code == 'stale_signature') rethrow;
      _token = null;
      await login();
      return call();
    }
  }

  void close() {
    api.close();
    _authed.close();
  }
}

/// How [BoxSession.send] types into a tab: `run` a line (and Enter, queued while the agent works), or `input` keys as
/// they are (`{Enter}`, `{Esc}`): the way to answer an agent's own dialog.
enum SendMode { run, input }
