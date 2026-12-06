import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_version.dart';
import '../../../core/connection/known_boxes.dart';
import '../../connection/application/connection_provider.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/domain/sysop_home.dart';
import '../domain/settings_info.dart';
import 'sysop_config.dart';

/// Screen 10's facts: the box (from the link and its diagnostics), its sysop (and whether this phone can change its
/// autonomy), this device (from its pairing), the
/// versions.
final settingsProvider = Provider<SettingsInfo>((ref) {
  final info = ref.watch(connectionInfoProvider);
  final home = ref.watch(sysopHomeProvider);
  final known = ref.watch(knownBoxesProvider).value?.current;
  return SettingsInfo(
    appVersion: appVersion,
    boxName: info?.boxName,
    source: info?.source,
    health: info?.health,
    address: info?.address,
    hasSysop: home?.hasSysop ?? false,
    autonomy: home?.autonomy ?? AutonomyLevel.unknown,
    canEditAutonomy: ref.watch(canEditAutonomyProvider),
    deviceName: known?.deviceName,
    deviceId: info?.deviceId,
    pairedAt: known?.pairedAt,
    apiVersion: info?.apiVersion,
    boxVersion: info?.boxVersion,
  );
});

/// What Settings does: forget the box this device follows.
final settingsActionsProvider = Provider<SettingsActions>(SettingsActions.new);

class SettingsActions {
  SettingsActions(this._ref);

  final Ref _ref;

  /// Forgets the current box here (its pairing, key and sign-in): the app is linked to nothing and shows Connect.
  Future<void> forgetCurrentBox() async {
    final current = (await _ref.read(knownBoxesProvider.future)).current;
    if (current != null) await _ref.read(knownBoxesProvider.notifier).forget(current.boxId);
  }
}
