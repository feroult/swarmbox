import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_client/swarmbox_client.dart';

import '../../../core/connection/demo_mode.dart';
import '../../../core/connection/known_boxes.dart';
import '../domain/pairing.dart';

/// The boxes of screen 01's list, the current one first.
final boxEntriesProvider = Provider<List<BoxEntry>>((ref) {
  final known = ref.watch(knownBoxesProvider).value ?? KnownBoxes.none;
  final entries = [
    for (final b in known.boxes)
      BoxEntry(
        boxId: b.boxId,
        name: b.name,
        host: b.base.hasPort ? '${b.base.host}:${b.base.port}' : b.base.host,
        pairedAt: b.pairedAt,
        revoked: b.revoked,
        current: b.boxId == known.current?.boxId,
      ),
  ];
  entries.sort((a, b) => (b.current ? 1 : 0) - (a.current ? 1 : 0));
  return entries;
});

/// This phone's platform, for the name it gives itself by default.
final devicePlatformProvider = Provider<DevicePlatform>((ref) => DevicePlatform.values.byName(contractPlatform()));

/// Screen 01's form: pairs with an address (no code: m-v1 1.8), or links to a known box.
class ConnectController extends Notifier<ConnectState> {
  @override
  ConnectState build() => const ConnectState();

  /// Pairs; true when this phone is now paired and linked to the box.
  Future<bool> pair({required String address, required String deviceName}) async {
    if (state.busy) return false;
    final base = boxApiBase(address);
    if (base == null) {
      state = const ConnectState(failure: PairFailure.badAddress);
      return false;
    }
    state = const ConnectState(busy: true);
    try {
      await ref.read(knownBoxesProvider.notifier).pair(base, deviceName: deviceName.trim());
      ref.read(demoModeProvider.notifier).leave(); // a real box now: the demo, if it was on, ends
      state = const ConnectState();
      return true;
    } on Object catch (e) {
      state = ConnectState(failure: failureOf(e), detail: e is BoxApiException ? e.error.message : null);
      return false;
    }
  }

  /// Links to a box of the list (and leaves the demo, if it was on).
  Future<void> select(String boxId) async {
    await ref.read(knownBoxesProvider.notifier).select(boxId);
    ref.read(demoModeProvider.notifier).leave();
  }

  /// Forgets a box of the list (one that unpaired this phone, say): its record, key, offline copy and sign-in.
  Future<void> forget(String boxId) => ref.read(knownBoxesProvider.notifier).forget(boxId);

  /// Forgets the last failure (the person is typing again).
  void clearFailure() {
    if (state.failure != null) state = const ConnectState();
  }
}

/// What a pairing's error means to the person. A 5xx without the box's body (Cloudflare's 502 or 530: the box is not
/// behind the tunnel now) is "unreachable", worth a retry, never "not a box" or "refused"; so is no answer in time (the
/// same key paired again is the same device, so a retry adds none).
PairFailure failureOf(Object error) => switch (error) {
  AccessSignInNeeded() => PairFailure.signInUnfinished,
  BoxApiException(error: final e) when e.code == 'code_needed' || e.code == 'bad_code' => PairFailure.boxTooOld,
  BoxApiException(error: final e) when e.code == 'rate_limited' => PairFailure.busy,
  BoxApiException(status: 422, error: final e) when e.code == 'blocked_action' => PairFailure.full,
  BoxApiException(status: 404) => PairFailure.notABox,
  BoxApiException() => PairFailure.refused,
  BoxProtocolError(:final status?) when status >= 500 => PairFailure.unreachable,
  BoxProtocolError() => PairFailure.notABox,
  BoxUnreachable() || BoxNoAnswer() => PairFailure.unreachable,
  _ => PairFailure.refused,
};

final connectControllerProvider = NotifierProvider<ConnectController, ConnectState>(ConnectController.new);
