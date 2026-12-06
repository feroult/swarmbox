import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/connection/known.dart';
import '../../../core/connection/link_status.dart';
import '../domain/preview_rows.dart';

/// How often the list is read again while the Previews screen is in front: the box probes each server when asked.
const previewsEvery = Duration(seconds: 10);

/// Whether the box serves its dev servers (`meta.capabilities` has `previews`), as the app knows it: unknown until the
/// box's meta arrives (the screen shows its skeleton), absent when the box says it does not (M70).
final previewsAvailableProvider = Provider<Known<String>>(
  (ref) => ref.watch(boxCapabilityProvider(BoxCapability.previews)),
);

/// Why preview writes (share, stop sharing, prune) cannot run now; null when they can.
enum PreviewsManageUnable {
  /// The box does not advertise `previews.manage` (older than m-v1 1.10 or read-only Studio link).
  noCapability,

  /// The link to the box is not live right now.
  notLive,
}

/// Whether the linked box advertises `previews.manage` (m-v1 1.10).
final previewsHasManageCapabilityProvider = Provider<bool>((ref) {
  ref.watch(boxLinkStatusProvider);
  final link = ref.watch(boxLinkProvider);
  return link != null && link.capabilities.contains(BoxCapability.previewsManage);
});

/// Why preview writes are unavailable right now; null when share, stop sharing and prune can run.
final previewsManageUnableProvider = Provider<PreviewsManageUnable?>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link == null) return PreviewsManageUnable.notLive;
  final status = ref.watch(boxLinkStatusProvider).value ?? link.status;
  if (link.kind == LinkKind.studio || !link.capabilities.contains(BoxCapability.previewsManage)) {
    return PreviewsManageUnable.noCapability;
  }
  if (status.health != LinkHealth.live) return PreviewsManageUnable.notLive;
  return null;
});

/// The outcome of a preview write (`share`, `remove`, `prune`).
sealed class PreviewWriteResult {
  const PreviewWriteResult();
}

/// A detected port was shared as a preview.
final class PreviewShared extends PreviewWriteResult {
  const PreviewShared({required this.port, this.publicUrl});

  final int port;
  final String? publicUrl;
}

/// One or more shared previews were stopped/removed.
final class PreviewRemoved extends PreviewWriteResult {
  const PreviewRemoved({required this.removed});

  final List<int> removed;
}

/// A preview write failed or was refused by the box; [message] carries the box's words when present.
final class PreviewWriteFailed extends PreviewWriteResult {
  const PreviewWriteFailed({required this.code, required this.message});

  final String code;
  final String message;
}

/// The Previews screen's list: read when it opens, again every [previewsEvery] while it is seen
/// ([PreviewsNotifier.visible]), and on a pull to refresh.
final previewsProvider = NotifierProvider.autoDispose<PreviewsNotifier, PreviewsState>(PreviewsNotifier.new);

/// What the screen shows: the sections (null before the first answer), whether the last read failed (the rows of the
/// one before stay), whether the box does not serve previews, and the ports that just came up.
class PreviewsState {
  const PreviewsState({this.sections, this.failed = false, this.unsupported = false, this.fresh = const {}});

  final PreviewSections? sections;
  final bool failed;
  final bool unsupported;

  /// The ports that came up at the last read (they slide in, with a light haptic).
  final Set<int> fresh;

  bool get loading => sections == null && !failed && !unsupported;
}

class PreviewsNotifier extends Notifier<PreviewsState> {
  Timer? _timer;
  List<PreviewRow>? _last;
  Future<void>? _reading;

  @override
  PreviewsState build() {
    ref.onDispose(() => _timer?.cancel());
    // The gate known at last (the box's meta arrived, or the box changed): read now rather than at the next beat.
    ref.listen(previewsAvailableProvider, (before, now) {
      if (before != now) unawaited(refresh());
    });
    visible(true);
    return const PreviewsState();
  }

  /// The screen is in front ([on]: read now and every [previewsEvery]) or not (the app went to the background).
  void visible(bool on) {
    _timer?.cancel();
    _timer = null;
    if (!on) return;
    _timer = Timer.periodic(previewsEvery, (_) => unawaited(refresh()));
    scheduleMicrotask(() {
      if (ref.mounted) unawaited(refresh());
    });
  }

  /// Reads the list now; one read at a time (a pull during a read waits for that read).
  Future<void> refresh() => _reading ??= _read().whenComplete(() => _reading = null);

  /// Shares a detected server on [port] as a preview, then refreshes the list so it animates into Shared.
  Future<PreviewWriteResult> share(int port) async {
    final link = ref.read(boxLinkProvider);
    if (link == null) return const PreviewWriteFailed(code: 'unreachable', message: '');
    try {
      final res = await link.sharePreview(port);
      if (ref.mounted) await _readAfterWrite();
      return PreviewShared(port: res.port, publicUrl: res.urls.public.firstOrNull);
    } on LinkRefusal catch (e) {
      return PreviewWriteFailed(code: e.code, message: e.message);
    } on Exception {
      return const PreviewWriteFailed(code: 'failed', message: '');
    }
  }

  /// Stops sharing [port]; pass [confirm] = true when the server still answers.
  Future<PreviewWriteResult> remove(int port, {bool confirm = false}) async {
    final link = ref.read(boxLinkProvider);
    if (link == null) return const PreviewWriteFailed(code: 'unreachable', message: '');
    try {
      final res = await link.removePreview(port, confirm: confirm);
      if (ref.mounted) await _readAfterWrite();
      return PreviewRemoved(removed: res.removed);
    } on LinkRefusal catch (e) {
      return PreviewWriteFailed(code: e.code, message: e.message);
    } on Exception {
      return const PreviewWriteFailed(code: 'failed', message: '');
    }
  }

  /// Stops sharing every down preview and refreshes the list.
  Future<PreviewWriteResult> prune() async {
    final link = ref.read(boxLinkProvider);
    if (link == null) return const PreviewWriteFailed(code: 'unreachable', message: '');
    try {
      final res = await link.prunePreviews();
      if (ref.mounted) await _readAfterWrite();
      return PreviewRemoved(removed: res.removed);
    } on LinkRefusal catch (e) {
      return PreviewWriteFailed(code: e.code, message: e.message);
    } on Exception {
      return const PreviewWriteFailed(code: 'failed', message: '');
    }
  }

  Future<void> _readAfterWrite() async {
    final inflight = _reading;
    if (inflight != null) await inflight;
    if (!ref.mounted) return;
    await refresh();
  }

  Future<void> _read() async {
    // Unknown is not absent (M70): until the box's meta says, the list stays loading; only a known absence is
    // "not served".
    switch (ref.read(previewsAvailableProvider)) {
      case Unknown():
        return;
      case Absent():
        state = const PreviewsState(unsupported: true);
        return;
      case Present():
    }
    final link = ref.read(boxLinkProvider);
    if (link == null) return;
    try {
      final list = await link.previews();
      if (!ref.mounted) return;
      final rows = [for (final p in list.previews) rowOf(p)];
      final fresh = cameUp(_last, rows);
      _last = rows;
      state = PreviewsState(sections: PreviewSections.of(rows), fresh: fresh);
    } on LinkRefusal catch (e) {
      if (!ref.mounted) return;
      state = e.code == 'unsupported'
          ? const PreviewsState(unsupported: true)
          : PreviewsState(sections: state.sections, failed: true);
    } on Exception {
      if (!ref.mounted) return;
      state = PreviewsState(sections: state.sections, failed: true);
    }
  }
}

/// A wire preview as the screen's row.
PreviewRow rowOf(wire.Preview p) => PreviewRow(
  port: p.port,
  name: p.name,
  shared: p.shared,
  health: switch (p.state) {
    wire.PreviewState.up => PreviewHealth.up,
    wire.PreviewState.listening => PreviewHealth.listening,
    wire.PreviewState.down => PreviewHealth.down,
    wire.PreviewState.unknown => PreviewHealth.unknown,
  },
  latencyMs: p.latencyMs,
  title: p.title,
  publicUrl: p.urls.public.firstOrNull,
  localUrl: p.urls.local.firstOrNull,
  repoName: p.repo?.name,
  branch: p.repo?.branch,
  isWorktree: p.repo?.isWorktree ?? false,
  command: p.command,
);
