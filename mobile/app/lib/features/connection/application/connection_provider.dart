import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_link.dart';
import '../../../core/connection/link_status.dart';
import '../../../core/connection/paired_link.dart';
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
    problem: status.problem,
    retryIn: status.retryIn,
  );
});

ConnectionHealth healthOf(LinkHealth health) => switch (health) {
  LinkHealth.connecting => ConnectionHealth.connecting,
  LinkHealth.live => ConnectionHealth.live,
  LinkHealth.degraded => ConnectionHealth.reconnecting,
  LinkHealth.needsLogin => ConnectionHealth.needsLogin,
  LinkHealth.incompatible => ConnectionHealth.incompatible,
};

/// What the diagnostics' button does: after a stop, try again; while reconnecting, try now.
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
}
