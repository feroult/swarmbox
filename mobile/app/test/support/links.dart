import 'dart:typed_data';

import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'app_harness.dart';

/// The demo box with what a test needs: a link not live, refusals by command, the screen reads counted, the step-ups
/// seen, a box without voice.
class TestLink extends DemoLink {
  TestLink({this.health = LinkHealth.live, this.only}) : super(box: FakeBox.design(clock: () => designMoment));

  final LinkHealth health;

  /// The box's capabilities instead of the demo's.
  final Set<String>? only;

  /// The next command of this name is refused with this code.
  final Map<String, String> refuse = {};

  /// The step-up each decide and send carried.
  final List<bool> stepUps = [];

  /// What each send typed into a tab: (tab, input or run, text).
  final List<(String, bool, String)> sends = [];

  /// While set, a command run in a tab (not keys) waits for it: the box still confirming it.
  Future<void>? runGate;

  /// How many times the screen was read.
  int screenReads = 0;

  @override
  LinkStatus get status => LinkStatus(health, since: designMoment, lastLive: designMoment);

  @override
  Set<String> get capabilities => only ?? super.capabilities;

  void _maybe(String command) {
    final code = refuse.remove(command);
    if (code != null) throw LinkRefusal(code, 'refused on purpose');
  }

  @override
  Future<String?> sendGoal(String text, {String? agentHint}) async {
    _maybe('goal');
    return super.sendGoal(text, agentHint: agentHint);
  }

  @override
  Future<void> stop() async {
    _maybe('stop');
    return super.stop();
  }

  @override
  Future<void> decide(String approvalId, {required bool allow, bool stepUp = false}) async {
    stepUps.add(stepUp);
    _maybe('decide');
    return super.decide(approvalId, allow: allow, stepUp: stepUp);
  }

  @override
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false}) async {
    stepUps.add(stepUp);
    sends.add((agentId, input, text));
    if (!input) await runGate;
    _maybe('send');
    return super.send(agentId, input: input, text: text, stepUp: stepUp);
  }

  /// The sizes the full-screen terminal asked for, and the releases (`null`), in order.
  final List<(String, int, int)?> sizes = [];

  @override
  Future<void> holdSize(String agentId, int cols, int rows) async => sizes.add((agentId, cols, rows));

  @override
  Future<void> releaseSize(String agentId) async => sizes.add(null);

  @override
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) {
    screenReads++;
    return super.screen(agentId, lines: lines, since: since);
  }

  @override
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint}) async {
    _maybe('voice');
    final answer = voiceAnswer;
    if (answer != null) {
      return VoiceResult(serverTime: designMoment, seq: box.snapshot.headSeq, ok: false, state: answer);
    }
    return super.sendVoice(wav, agentHint: agentHint);
  }

  /// What the voice service answers instead of the demo's (null: the demo's).
  VoiceState? voiceAnswer;
}
