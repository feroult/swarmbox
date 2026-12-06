import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show PreviewState, UsagePeriod, Worktree;

import '../../../core/connection/box_link.dart';
import '../../../core/connection/known.dart';
import '../../connection/application/connection_provider.dart';
import '../../connection/domain/connection_info.dart';

/// What the Box hub lists: the box, its link, and which of its rows the box serves (a row it lacks is not shown; a row
/// whose capability is not known yet shows, with a placeholder for its value: M70).
@immutable
final class BoxHub {
  const BoxHub({
    this.boxName,
    this.health,
    this.source,
    this.address,
    this.apiVersion,
    this.boxVersion,
    this.previews = const Known.unknown(),
    this.usage = const Known.unknown(),
    this.files = const Known.unknown(),
  });

  final String? boxName;
  final ConnectionHealth? health;

  /// How the app reaches the box (paired, the demo, the Studio's view), and where it is.
  final ConnectionSource? source;
  final String? address;

  /// The box's `/m/v1` version and its own release.
  final String? apiVersion;
  final String? boxVersion;

  /// The box serves its dev servers, what its agents spent, its files (m-v1 1.9 capabilities): unknown until its
  /// meta arrives.
  final Known<String> previews;
  final Known<String> usage;
  final Known<String> files;
}

final boxHubProvider = Provider<BoxHub>((ref) {
  final info = ref.watch(connectionInfoProvider);
  return BoxHub(
    boxName: info?.boxName,
    health: info?.health,
    source: info?.source,
    address: info?.address,
    apiVersion: info?.apiVersion,
    boxVersion: info?.boxVersion,
    previews: ref.watch(boxCapabilityProvider(BoxCapability.previews)),
    usage: ref.watch(boxCapabilityProvider(BoxCapability.usage)),
    files: ref.watch(boxCapabilityProvider(BoxCapability.files)),
  );
});

/// How often the hub reads the previews again while it is on screen.
const livePreviewsEvery = Duration(seconds: 10);

/// How many of the box's dev servers answer now: read when the hub opens and every [livePreviewsEvery] while it is on
/// screen. Nothing on a box without previews; a failed read keeps the last count.
final livePreviewCountProvider = StreamProvider.autoDispose<int>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link == null || !ref.watch(boxHubProvider.select((h) => h.previews.isPresent))) return const Stream.empty();
  final out = StreamController<int>();
  Future<void> read() async {
    try {
      final list = await link.previews();
      if (!out.isClosed) out.add(list.previews.where((p) => p.state == PreviewState.up).length);
    } on Exception {
      // The count on screen stays as it was; the next read tries again.
    }
  }

  unawaited(read());
  final timer = Timer.periodic(livePreviewsEvery, (_) => unawaited(read()));
  ref.onDispose(() {
    timer.cancel();
    unawaited(out.close());
  });
  return out.stream;
});

/// What the agents spent in the last 24 hours, in US dollars; null on a box without usage.
final todaySpendProvider = FutureProvider.autoDispose<double?>((ref) async {
  final link = ref.watch(boxLinkProvider);
  if (link == null || !ref.watch(boxHubProvider.select((h) => h.usage.isPresent))) return null;
  final report = await link.usage(period: UsagePeriod.day);
  return report.total.cost;
});

/// One worktree the hub's Worktrees row offers: its id (what its screen opens), its branch, the branch it merges into,
/// and its repository.
typedef HubWorktree = ({String worktreeId, String branch, String base, String repo});

/// The box's worktrees, in its repositories' order, for the hub's Worktrees row; empty before the first snapshot.
final hubWorktreesProvider = Provider<List<HubWorktree>>((ref) {
  final snapshot = ref.watch(boxSnapshotProvider).value;
  if (snapshot == null) return const [];
  final names = {for (final f in snapshot.folders) f.folderId: f.name};
  final order = {for (final (i, f) in snapshot.folders.indexed) f.folderId: i};
  final list = [...snapshot.worktrees]
    ..sort((a, b) => (order[a.folderId] ?? 1 << 20).compareTo(order[b.folderId] ?? 1 << 20));
  return [
    for (final Worktree w in list)
      (worktreeId: w.worktreeId, branch: w.branch, base: w.base, repo: names[w.folderId] ?? ''),
  ];
});
