import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show PreviewState, UsagePeriod;

import '../../../core/connection/box_link.dart';
import '../../connection/application/connection_provider.dart';
import '../../connection/domain/connection_info.dart';

/// What the Box hub lists: the box, its link, and which of its rows the box serves (a row it lacks is not shown).
@immutable
final class BoxHub {
  const BoxHub({this.boxName, this.health, this.previews = false, this.usage = false, this.files = false});

  final String? boxName;
  final ConnectionHealth? health;

  /// The box serves its dev servers, what its agents spent, its files (m-v1 1.9 capabilities).
  final bool previews;
  final bool usage;
  final bool files;
}

final boxHubProvider = Provider<BoxHub>((ref) {
  final info = ref.watch(connectionInfoProvider);
  ref.watch(boxLinkStatusProvider); // the capabilities arrive with the box's meta, after the link
  final caps = ref.watch(boxLinkProvider)?.capabilities ?? const <String>{};
  return BoxHub(
    boxName: info?.boxName,
    health: info?.health,
    previews: caps.contains(BoxCapability.previews),
    usage: caps.contains(BoxCapability.usage),
    files: caps.contains(BoxCapability.files),
  );
});

/// How often the hub reads the previews again while it is on screen.
const livePreviewsEvery = Duration(seconds: 10);

/// How many of the box's dev servers answer now: read when the hub opens and every [livePreviewsEvery] while it is on
/// screen. Nothing on a box without previews; a failed read keeps the last count.
final livePreviewCountProvider = StreamProvider.autoDispose<int>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link == null || !ref.watch(boxHubProvider.select((h) => h.previews))) return const Stream.empty();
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
  if (link == null || !ref.watch(boxHubProvider.select((h) => h.usage))) return null;
  final report = await link.usage(period: UsagePeriod.day);
  return report.total.cost;
});
