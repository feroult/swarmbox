import '../../connection/domain/connection_info.dart';
import '../../sysop/domain/sysop_home.dart';

/// Screen 10, as plain values: the box, its sysop, this device, the versions.
final class SettingsInfo {
  const SettingsInfo({
    required this.appVersion,
    this.boxName,
    this.source,
    this.health,
    this.address,
    this.hasSysop = false,
    this.autonomy = AutonomyLevel.unknown,
    this.canEditAutonomy = false,
    this.deviceName,
    this.deviceId,
    this.pairedAt,
    this.apiVersion,
    this.boxVersion,
  });

  /// Null without a box.
  final String? boxName;
  final ConnectionSource? source;
  final ConnectionHealth? health;
  final String? address;
  final bool hasSysop;
  final AutonomyLevel autonomy;

  /// Whether this phone can change [autonomy] (else it is changed on the box).
  final bool canEditAutonomy;

  /// What this device is called for the box, and its id there.
  final String? deviceName;
  final String? deviceId;
  final DateTime? pairedAt;

  final String appVersion;
  final String? apiVersion;
  final String? boxVersion;

  /// A paired box, which this device can forget (not the demo, not the Studio's read-only view).
  bool get canForget => source == ConnectionSource.paired;
}
