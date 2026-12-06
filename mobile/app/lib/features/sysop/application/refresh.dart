import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_link.dart';
import '../../../core/connection/link_status.dart';

/// Pull to refresh on home (mobile plan M11): the link tries again now ([BoxLink.wake]), which reads the box's state
/// afresh when it was not live. The pull ends when the link is live again (a live link is current already: its events
/// keep it so), or after [patience], so the indicator never spins forever on a box that is away.
final homeRefreshProvider = Provider<Future<void> Function({Duration patience})>(
  (ref) => ({Duration patience = const Duration(seconds: 4)}) async {
    final link = ref.read(boxLinkProvider);
    if (link == null) return;
    link.wake();
    if (link.status.health == LinkHealth.live) {
      // Nothing to wait for; a moment, so the pull is seen to have been taken.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      return;
    }
    final settled = Completer<void>();
    final subs = [
      link.statusChanges.listen((s) {
        if (s.health == LinkHealth.live || s.halted) {
          if (!settled.isCompleted) settled.complete();
        }
      }),
      link.changes.listen((_) {
        if (!settled.isCompleted) settled.complete();
      }),
    ];
    try {
      await settled.future.timeout(patience, onTimeout: () {});
    } finally {
      for (final s in subs) {
        unawaited(s.cancel());
      }
    }
  },
);
