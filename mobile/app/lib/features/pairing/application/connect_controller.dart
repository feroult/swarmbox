import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_client/swarmbox_client.dart';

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

/// Screen 01's form: pairs with an address and a one-time code, or links to a known box.
class ConnectController extends Notifier<ConnectState> {
  @override
  ConnectState build() => const ConnectState();

  /// Pairs; true when this phone is now paired and linked to the box. An empty [code] pairs without one, through the
  /// box's Access login (plan D-n); a box that wants one says so, and the form then asks for it ([ConnectState.askCode]).
  Future<bool> pair({required String address, required String code, required String deviceName}) async {
    if (state.busy) return false;
    final askCode = state.askCode;
    final base = boxApiBase(address);
    if (base == null) {
      state = ConnectState(failure: PairFailure.badAddress, askCode: askCode);
      return false;
    }
    state = ConnectState(busy: true, askCode: askCode);
    final typed = code.trim();
    try {
      await ref
          .read(knownBoxesProvider.notifier)
          .pair(base, code: typed.isEmpty ? null : typed, deviceName: deviceName.trim());
      state = const ConnectState();
      return true;
    } on Object catch (e) {
      final failure = failureOf(e);
      state = ConnectState(failure: failure, askCode: askCode || failure == PairFailure.codeNeeded);
      return false;
    }
  }

  /// Links to a box of the list.
  Future<void> select(String boxId) => ref.read(knownBoxesProvider.notifier).select(boxId);

  /// Forgets the last failure (the person is typing again).
  void clearFailure() {
    if (state.failure != null) state = ConnectState(askCode: state.askCode);
  }
}

/// What a pairing's error means to the person.
PairFailure failureOf(Object error) => switch (error) {
  AccessSignInNeeded() => PairFailure.signInUnfinished,
  BoxApiException(error: final e) when e.code == 'bad_code' => PairFailure.badCode,
  BoxApiException(error: final e) when e.code == 'code_needed' => PairFailure.codeNeeded,
  BoxApiException(error: final e) when e.code == 'rate_limited' => PairFailure.busy,
  BoxApiException(status: 404) => PairFailure.notABox,
  BoxApiException() => PairFailure.refused,
  BoxProtocolError() => PairFailure.notABox,
  BoxUnreachable() => PairFailure.unreachable,
  _ => PairFailure.refused,
};

final connectControllerProvider = NotifierProvider<ConnectController, ConnectState>(ConnectController.new);
