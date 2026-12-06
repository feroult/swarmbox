import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../domain/preview_rows.dart';

/// How often the list is read again while the Previews screen is in front: the box probes each server when asked.
const previewsEvery = Duration(seconds: 10);

/// Whether the box serves its dev servers (`meta.capabilities` has `previews`): without it the way in is hidden.
final previewsAvailableProvider = Provider<bool>((ref) {
  ref.watch(boxLinkStatusProvider); // the capabilities arrive with the box's meta, after the link
  final link = ref.watch(boxLinkProvider);
  return link != null && link.capabilities.contains(BoxCapability.previews);
});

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

  Future<void> _read() async {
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
