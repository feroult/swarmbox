import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'box_link.dart';

/// The phone's clock, in UTC: the one source of "now" for everything below (tests replace it).
final phoneClockProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

/// How far the box's clock is from the phone's: every answer carries the box's time, which is the reference for
/// deadlines (03 §3.5). Taken when a state arrives.
final boxClockOffsetProvider = Provider<Duration>((ref) {
  final snapshot = ref.watch(boxSnapshotProvider).value;
  return snapshot == null ? Duration.zero : snapshot.serverTime.difference(ref.read(phoneClockProvider)());
});

/// The phone's clock, a tick a second: what countdowns follow.
final tickProvider = StreamProvider<DateTime>((ref) async* {
  final clock = ref.watch(phoneClockProvider);
  yield clock();
  yield* Stream<DateTime>.periodic(const Duration(seconds: 1), (_) => clock());
});

/// The box's time now, to the second.
final boxNowProvider = Provider<DateTime>((ref) {
  final now = ref.watch(tickProvider).value ?? ref.read(phoneClockProvider)();
  return now.add(ref.watch(boxClockOffsetProvider));
});
