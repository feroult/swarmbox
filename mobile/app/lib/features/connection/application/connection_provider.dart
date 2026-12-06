import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_client/swarmbox_client.dart';

import '../../../core/connection/access.dart';
import '../../../core/connection/box_link.dart';
import '../../../core/connection/known_boxes.dart';
import '../../../core/connection/link_status.dart';
import '../../../core/connection/paired_link.dart';
import '../../../core/security/step_up.dart';
import '../domain/connection_info.dart';

/// The link's state as screen 04's head and the diagnostics show it; null without a box.
final connectionInfoProvider = Provider<ConnectionInfo?>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link == null) return null;
  final status = ref.watch(boxLinkStatusProvider).value ?? link.status;
  final snapshot = ref.watch(boxSnapshotProvider).value;
  final meta = link.meta;
  final paired = link is PairedLink ? link : null;
  return ConnectionInfo(
    health: healthOf(status.health),
    source: switch (link.kind) {
      LinkKind.box => ConnectionSource.paired,
      LinkKind.demo => ConnectionSource.demo,
      LinkKind.studio => ConnectionSource.studio,
    },
    boxName: meta.name,
    since: status.since,
    address: paired == null
        ? null
        : (paired.base.hasPort ? '${paired.base.host}:${paired.base.port}' : paired.base.host),
    deviceId: paired?.deviceId,
    apiVersion: meta.boxVersion.isEmpty ? null : meta.apiVersion,
    boxVersion: meta.boxVersion.isEmpty ? null : meta.boxVersion,
    headSeq: snapshot?.headSeq.toString(),
    lastLive: status.lastLive,
    problem: switch (status.problem) {
      null => null,
      final p => ConnectionProblem(
        ConnectionProblemKind.values.byName(p.kind.name),
        detail: p.detail,
        boxApi: p.boxApi,
        minApp: p.minApp,
        thisApp: p.thisApp,
      ),
    },
    retryIn: status.retryIn,
    canSignIn: paired != null && paired.canSignIn,
  );
});

ConnectionHealth healthOf(LinkHealth health) => switch (health) {
  LinkHealth.connecting => ConnectionHealth.connecting,
  LinkHealth.live => ConnectionHealth.live,
  LinkHealth.degraded => ConnectionHealth.reconnecting,
  LinkHealth.needsLogin => ConnectionHealth.needsLogin,
  LinkHealth.incompatible => ConnectionHealth.incompatible,
};

/// What the Connection screen's rows do: reconnect (after a stop, try again; while reconnecting, try now), sign in,
/// pair again, and forget the box.
/// Whether the app knows yet if it has a box: false while the paired boxes are still read from this device.
final connectionSettledProvider = Provider<bool>((ref) => ref.watch(boxLinkSettledProvider));

/// A loading screen's Retry before the app knows its box: the paired boxes read again from this device (M67).
final pairedBoxesRetryProvider = Provider<void Function()>(
  (ref) =>
      () => ref.invalidate(knownBoxesProvider),
);

final connectionActionsProvider = Provider<ConnectionActions>(ConnectionActions.new);

class ConnectionActions {
  ConnectionActions(this._ref);

  final Ref _ref;

  Future<void> tryAgain() async {
    final link = _ref.read(boxLinkProvider);
    if (link == null) return;
    if (link.status.halted) {
      await link.retry();
    } else {
      link.wake();
    }
  }

  /// "Sign in": the Cloudflare Access login in the browser (plan D-m), then the link again. A box that went behind
  /// Access after its pairing gets its client first (discovery, registration), kept with the box. Throws
  /// [AccessSignInNeeded] when the browser came back without a sign-in.
  Future<void> signIn() async {
    final link = _ref.read(boxLinkProvider);
    if (link is! PairedLink || !link.canSignIn) return;
    final known = _ref.read(knownBoxesProvider.notifier);
    final boxId = link.meta.boxId;
    final browser = _ref.read(browserLoginProvider);
    final gate = link.gate;
    if (gate != null) {
      await gate.signIn(browser);
      await link.retry();
      return;
    }
    final client = await AccessClient.discover(
      link.accessRequired!,
      redirectUri: accessRedirect,
      resource: link.base.toString(),
    );
    final fresh = AccessGate(client, onRefreshToken: (token) => known.keepAccessRefresh(boxId, token));
    try {
      await fresh.signIn(browser);
    } finally {
      fresh.close();
    }
    await known.setAccess(boxId, client); // the box changes: its link is made again, with its gate
  }

  /// A new pairing with the current box, at its address and under this phone's name. The old pairing is replaced only
  /// when the new one succeeds, so a failure (the box out of reach) loses nothing. Throws the pairing's errors.
  Future<void> pairAgain() async {
    final box = (await _ref.read(knownBoxesProvider.future)).current;
    if (box == null) return;
    await _ref.read(knownBoxesProvider.notifier).pair(box.base, deviceName: box.deviceName ?? '');
  }

  /// The step-up before forgetting the box: the platform's biometric or PIN, or [confirm] (the exact action) where
  /// there is none. False when the person cancelled.
  Future<bool> attest({required String reason, required Future<bool> Function() confirm}) async {
    final stepUp = _ref.read(stepUpProvider);
    return switch (await stepUp.kind()) {
      StepUpKind.biometric => stepUp.biometric(reason),
      StepUpKind.confirm => confirm(),
    };
  }

  /// Forgets the current box here (its record, key, offline copy and sign-in); the app returns to Connect.
  Future<void> forget() async {
    final box = (await _ref.read(knownBoxesProvider.future)).current;
    if (box != null) await _ref.read(knownBoxesProvider.notifier).forget(box.boxId);
  }
}
