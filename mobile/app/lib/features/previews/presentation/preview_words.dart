import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/preview_rows.dart';

/// What a row is called: the name it was shared with, else its page's title, else the program that listens, else its
/// port.
String previewName(PreviewRow row) => row.name ?? row.title ?? row.command ?? ':${row.port}';

/// Its state in one word (Up, Listening, Down).
String previewStateWord(BuildContext context, PreviewHealth health) => context.l10n.previewsState(health.name);

/// Its state's icon: a filled check when it answers, an ear-like dot when it only listens, a cloud off when down.
IconData previewStateIcon(PreviewHealth health) => switch (health) {
  PreviewHealth.up => Icons.check_circle_rounded,
  PreviewHealth.listening => Icons.sensors_rounded,
  PreviewHealth.down => Icons.cloud_off_rounded,
  PreviewHealth.unknown => Icons.help_outline_rounded,
};

/// Its state's colour: green up, amber listening, red down, dim otherwise.
Color previewStateColor(SbColors c, PreviewHealth health) => switch (health) {
  PreviewHealth.up => c.success,
  PreviewHealth.listening => c.warning,
  PreviewHealth.down => c.danger,
  PreviewHealth.unknown => c.textDim,
};
