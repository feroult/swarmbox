import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/security/step_up.dart';
import '../../sysop/application/commands.dart' show CommandFailure, CommandFailureKind, failureOf;
import '../../sysop/domain/sysop_home.dart';

/// The autonomy levels, from the least the sysop does alone to the most: the order of Settings › Autonomy's list.
const autonomyLevels = [
  AutonomyLevel.confirmAll,
  AutonomyLevel.confirmRisky,
  AutonomyLevel.auto,
  AutonomyLevel.fullAuto,
];

/// Whether going from [from] to [to] gives the sysop more autonomy (an unknown level counts as the least), which asks
/// for the step-up first.
bool raisesAutonomy(AutonomyLevel from, AutonomyLevel to) => autonomyLevels.indexOf(to) > autonomyLevels.indexOf(from);

/// Whether this phone can change the sysop's autonomy: a box (or the demo) that serves the sysop, not the Studio's
/// read-only view. False: Settings shows it, and says it is changed on the box.
final canEditAutonomyProvider = Provider<bool>((ref) {
  final link = ref.watch(boxLinkProvider);
  return link != null && link.kind != LinkKind.studio && link.capabilities.contains('sysop');
});

/// Changes the sysop's configuration through the link (`PATCH /m/v1/sysop/config`).
final sysopConfigProvider = Provider<SysopConfig>(SysopConfig.new);

class SysopConfig {
  SysopConfig(this._ref);

  final Ref _ref;

  /// Sets the sysop's autonomy to [level]. Throws a [CommandFailure] the screen can say.
  Future<void> setAutonomy(AutonomyLevel level) async {
    final link = _ref.read(boxLinkProvider) ?? (throw const CommandFailure(CommandFailureKind.unreachable));
    try {
      await link.updateSysopConfig(switch (level) {
        AutonomyLevel.fullAuto => wire.Autonomy.fullAuto,
        AutonomyLevel.auto => wire.Autonomy.auto,
        AutonomyLevel.confirmRisky => wire.Autonomy.confirmRisky,
        AutonomyLevel.confirmAll => wire.Autonomy.confirmAll,
        AutonomyLevel.unknown => throw const CommandFailure(CommandFailureKind.refused),
      });
    } on LinkRefusal catch (r) {
      throw CommandFailure(failureOf(r.code));
    }
  }

  /// Whether this device's step-up is the platform's biometric or PIN (then the screen confirms in words first).
  Future<bool> hasBiometric() async => await _ref.read(stepUpProvider).kind() == StepUpKind.biometric;

  /// The step-up before more autonomy: the platform's biometric or PIN, saying [reason], on a phone; elsewhere
  /// [confirm], the screen's explicit confirmation of the exact change. False: cancelled, and nothing is sent.
  Future<bool> attest({required String reason, required Future<bool> Function() confirm}) async {
    final stepUp = _ref.read(stepUpProvider);
    return switch (await stepUp.kind()) {
      StepUpKind.biometric => stepUp.biometric(reason),
      StepUpKind.confirm => confirm(),
    };
  }
}
