import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

/// How this device attests a step-up before a risky command (sysop-first-design §11; contracts/README.md, "Signed
/// commands"): the platform's biometric or PIN on a phone, or, where there is none (the web, a desktop, a phone without
/// a lock), an explicit confirmation of the exact action, which the screen asks for.
enum StepUpKind { biometric, confirm }

/// The step-up of this device. Attested by the app in this version (the box trusts `step_up=1` in the signed header);
/// the key in secure hardware that would let the box check it comes later (06 §6.3, plan 3.8).
abstract interface class StepUp {
  /// Which kind this device can do now.
  Future<StepUpKind> kind();

  /// Asks the platform's biometric or PIN, saying [reason]; false when the person cancels or it fails.
  Future<bool> biometric(String reason);
}

/// local_auth on iOS and Android (Face ID, Touch ID, a fingerprint, or the device's PIN); a confirmation elsewhere.
class PlatformStepUp implements StepUp {
  PlatformStepUp({LocalAuthentication? auth}) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  static bool get _phone =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  @override
  Future<StepUpKind> kind() async {
    if (!_phone) return StepUpKind.confirm;
    try {
      return await _auth.isDeviceSupported() ? StepUpKind.biometric : StepUpKind.confirm;
    } on Object {
      return StepUpKind.confirm;
    }
  }

  @override
  Future<bool> biometric(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } on Object {
      return false; // cancelled, locked out, not enrolled: nothing is sent
    }
  }
}

/// The device's step-up (a test gives its own).
final stepUpProvider = Provider<StepUp>((ref) => PlatformStepUp());
