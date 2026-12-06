import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/connection_info.dart';

/// The dot a row shows for the link's [health] (Settings, the Box hub).
SbDot healthDot(ConnectionHealth? health) => switch (health) {
  ConnectionHealth.live => SbDot.done,
  ConnectionHealth.connecting => SbDot.working,
  ConnectionHealth.reconnecting => SbDot.blocked,
  ConnectionHealth.needsLogin || ConnectionHealth.incompatible => SbDot.error,
  null => SbDot.idle,
};

/// The word a row shows for the link's [health] (Settings, the Box hub).
String? healthWord(BuildContext context, ConnectionHealth? health) {
  final l10n = context.l10n;
  return switch (health) {
    ConnectionHealth.live => l10n.connectionLive,
    ConnectionHealth.connecting => l10n.connectionConnecting,
    ConnectionHealth.reconnecting => l10n.connectionReconnecting,
    ConnectionHealth.needsLogin => l10n.connectionNeedsLogin,
    ConnectionHealth.incompatible => l10n.connectionIncompatible,
    null => null,
  };
}
