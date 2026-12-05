import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../storage/local_cache.dart';
import 'known_boxes.dart';
import 'link_status.dart';
import 'paired_link.dart';

/// The box refused a command, with its own error code (04 §4.1: `approval_expired`, `no_such_approval`, …). Every
/// [BoxLink] reports refusals this way, whatever its transport.
final class LinkRefusal implements Exception {
  const LinkRefusal(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'LinkRefusal($code: $message)';
}

/// Where a link's box comes from, as the head of screen 04 marks it.
enum LinkKind {
  /// A paired box, through `/m/v1`: no mark.
  box,

  /// The demo box, in memory: DEMO.
  demo,

  /// The Web Studio's own state, read-only, before `/m/v1` (plan D-l): READ-ONLY.
  studio,
}

/// A live `sysop.notify` event delivered over the box's event stream (1.6).
final class SysopNotification {
  const SysopNotification({required this.notify, required this.at, required this.seq});

  final SysopNotify notify;
  final DateTime at;
  final Seq seq;
}

/// Tracks which agent Lens is currently visible so foreground presence preserves `agent_id`.
class ActiveLensTracker {
  String? agentId;
}

/// Holds the active Lens agent id without Riverpod build-cycle restrictions.
final activeLensProvider = Provider<ActiveLensTracker>((_) => ActiveLensTracker());

/// The app's way to one box: its state, live, and the commands a person sends: a paired box ([PairedLink]), the demo
/// box in memory, or the Studio bridge.
abstract interface class BoxLink {
  /// What the screens say about where the box's state comes from.
  LinkKind get kind;

  BoxMeta get meta;

  /// The state now; null until the first one arrives.
  Snapshot? get snapshot;

  /// Every new state, as events arrive.
  Stream<Snapshot> get changes;

  /// Where the link is (02's state machine): live, degraded, stopped until the person acts.
  LinkStatus get status;

  /// Every new [status].
  Stream<LinkStatus> get statusChanges;

  /// The app is back in the foreground, or the network changed: try again now rather than at the backoff's time.
  void wake();

  /// After needsLogin or incompatible: try again (the person asked).
  Future<void> retry();

  /// What the box can do (`meta.capabilities`: `voice.box_stt`, `summaries`, …); a command it lacks is not offered.
  Set<String> get capabilities;

  // The commands (m-v1 1.3, sysop-first-design §11). Each throws a [LinkRefusal] with the box's code when it is not
  // taken (`approval_expired`, `step_up_required`, `sysop_down`, …), or `unreachable`, `sign_in_needed`, `read_only`.
  // None is sent twice on its own: what may have been applied is the person's to send again.

  /// Allows or cancels a held action. [stepUp]: the person passed the step-up (biometric, PIN, or the web's explicit
  /// confirmation): the box needs it to allow a `high` risk.
  Future<void> decide(String approvalId, {required bool allow, bool stepUp = false});

  /// Answers the sysop's question in words, or with one of its options' text.
  Future<void> answer(String questionId, String text);

  /// Sends a goal to the sysop, [agentHint] the pointed agent; while a goal runs, it steers it. The goal's id when the
  /// box says it.
  Future<String?> sendGoal(String text, {String? agentHint});

  /// Ends the sysop's turn at once.
  Future<void> stop();

  /// Types straight into a tab: [input] keys into its own dialog (`1`, `{Enter}`), or a line to run. Into a `blocked`
  /// agent it needs [stepUp].
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false});

  /// Asks the sysop for a summary of a tab now; it comes as the agent's update.
  Future<void> requestSummary(String agentId);

  /// The tab's terminal shown full screen (1.4, `terminal.size`): its PTY at [cols] × [rows], this device its active
  /// one, held 60 s; sent again to keep it. Nothing on a box without the capability, the demo or the Studio.
  Future<void> holdSize(String agentId, int cols, int rows);

  /// The size given back to the Studio, at once.
  Future<void> releaseSize(String agentId);

  /// The tab's redacted screen, its last [lines]; null when it did not change since [since] (the last one's `sig`).
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since});

  /// A recording (WAV, 16 kHz mono 16-bit) for the sysop, [agentHint] the pointed agent: what the voice service did
  /// with it (sent, nothing heard, nobody listening, busy) is the result, not a refusal.
  Future<VoiceResult> sendVoice(Uint8List wav, {String? agentHint});

  /// Deterministic agent/shell creation (0 LLM).
  Future<CreateAgentResult> createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
  });

  /// Deterministic tab close.
  Future<void> closeAgent(String agentId, {bool? dropPin});

  /// Deterministic tab rename.
  Future<void> renameAgent(String agentId, String title);

  /// Deterministic tab interrupt (Ctrl+C).
  Future<void> interruptAgent(String agentId);

  /// Deterministic structured dialog response (1-gesture, atomic dialog_id).
  Future<void> respondDialog(String agentId, String optionId, {required String dialogId, bool stepUp = false});

  /// Deterministic wake of a parked session (0 LLM).
  Future<WakeParkedResult> wakeParked(String pinId, {String? worktreeChoice});

  /// Deterministic worktree merge (0 LLM); returns conflict info without dirtying the repo.
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean});

  /// Resets the sysop conversation (new session).
  Future<void> resetSysop();

  /// Updates the sysop's autonomy configuration.
  Future<void> updateSysopConfig(Autonomy autonomy);

  /// Preview-only voice transcription (returns text + confidence + riskyHint without publishing a goal).
  /// Generates a fresh signed request on every call/retry.
  Future<VoiceTranscriptResult> transcribeVoice(Uint8List wav, {String? agentHint});

  /// Tells the box whether the app is in foreground or background, and optionally which agent Lens is open (1.6).
  void sendPresence(PresenceState state, {String? agentId});

  /// Tells the box the highest journal [seq] this device has seen (1.6).
  void ack(Seq seq);

  /// Cross-device read state synced from Web Studio or another device (1.6).
  Stream<ReadSyncedFrame> get readSynced;

  /// Live `sysop.notify` events routed by the attention engine (1.6).
  Stream<SysopNotification> get notifications;

  /// Structured N4 micro-briefing (`GET /m/v1/briefing`), or null when unsupported (1.6).
  Future<Briefing?> getBriefing({Seq? since});

  Future<void> close();
}

/// The box the app is linked to: the current paired box, or null before one is paired (the demo and the Studio bridge
/// override it at start: main.dart).
final boxLinkProvider = Provider<BoxLink?>((ref) {
  // The link follows who the box is, not what rotates (its Access refresh token is kept apart: known_boxes.dart).
  final current = ref.watch(knownBoxesProvider.select((k) => k.value?.current));
  if (current == null) return null;
  final box = current;
  final known = ref.read(knownBoxesProvider.notifier);
  final access = box.access;
  final link = PairedLink(
    box.pairing,
    gate: access == null
        ? null
        : AccessGate(
            access,
            loadRefreshToken: () => known.accessRefresh(box.boxId),
            onRefreshToken: (token) => unawaited(known.keepAccessRefresh(box.boxId, token)),
          ),
    onRevoked: () => unawaited(known.markRevoked(box.boxId)),
  );
  ref.onDispose(link.close);
  return link;
});

/// The linked box's [LinkStatus], live; null without a box.
final boxLinkStatusProvider = StreamProvider<LinkStatus?>((ref) async* {
  final link = ref.watch(boxLinkProvider);
  if (link == null) {
    yield null;
    return;
  }
  yield link.status;
  yield* link.statusChanges;
});

/// Whether the app knows yet if it has a box: false while the paired boxes load (a blank start, not a flash of Connect).
final boxLinkSettledProvider = Provider<bool>((ref) {
  final overridden = ref.watch(boxLinkProvider) != null;
  return overridden || !ref.watch(knownBoxesProvider).isLoading;
});

/// How often, at most, [boxSnapshotProvider] writes the offline copy of the snapshot while events stream in.
const snapshotPersistEvery = Duration(seconds: 5);

/// The linked box's state, live (or restored from offline cache until the box answers); null without a box.
final boxSnapshotProvider = StreamProvider<Snapshot?>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link == null) return Stream.value(null);

  final cache = ref.read(localCacheStoreProvider);
  final key = snapshotCacheKey(link.meta.boxId);
  final controller = StreamController<Snapshot?>();
  var gotLive = false;

  // The offline copy is one Keychain write of the whole snapshot: the first goes at once, the next at most every
  // [snapshotPersistEvery] (the newest of what came meanwhile), and what is pending goes when the app leaves the screen
  // or the link changes.
  Snapshot? pending;
  Timer? quiet;
  void write(Snapshot snap) {
    try {
      unawaited(cache.write(key, jsonEncode(snap.toJson())));
    } on Object {
      // Best-effort offline cache.
    }
  }

  void flush() {
    quiet?.cancel();
    quiet = null;
    final snap = pending;
    pending = null;
    if (snap != null) write(snap);
  }

  void persist(Snapshot snap) {
    if (quiet != null) {
      pending = snap;
      return;
    }
    write(snap);
    quiet = Timer(snapshotPersistEvery, () {
      quiet = null;
      final snap = pending;
      pending = null;
      if (snap != null) persist(snap);
    });
  }

  // Leaving the screen (the app to the background, or closing) is the last sure moment to write.
  final lifecycle = AppLifecycleListener(onHide: flush, onPause: flush, onDetach: flush);

  // Subscribe synchronously before any async cache read so broadcast events from link.changes are never missed.
  final sub = link.changes.listen(
    (snap) {
      gotLive = true;
      persist(snap);
      if (!controller.isClosed) controller.add(snap);
    },
    onError: (Object e, StackTrace st) {
      if (!controller.isClosed) controller.addError(e, st);
    },
    onDone: () {
      if (!controller.isClosed) unawaited(controller.close());
    },
  );

  ref.onDispose(() {
    lifecycle.dispose();
    flush();
    unawaited(sub.cancel());
    if (!controller.isClosed) unawaited(controller.close());
  });

  final first = link.snapshot;
  if (first != null) {
    gotLive = true;
    persist(first);
    controller.add(first);
  } else {
    unawaited(() async {
      final raw = await cache.read(key);
      if (gotLive || controller.isClosed) return;
      final liveNow = link.snapshot;
      if (liveNow != null) {
        gotLive = true;
        persist(liveNow);
        controller.add(liveNow);
        return;
      }
      if (raw != null) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, Object?> && !gotLive && !controller.isClosed) {
            controller.add(Snapshot.fromJson(decoded));
          }
        } on Object {
          // Ignore corrupted cache entry.
        }
      }
    }());
  }

  return controller.stream;
});
