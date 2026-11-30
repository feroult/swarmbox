import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../application/commands.dart';
import '../domain/sysop_home.dart';

/// How the screens say why a command did not go, and why a control is disabled.
extension CommandWords on BuildContext {
  String failureWords(CommandFailureKind kind) => l10n.commandFailure(kind.name);

  String unableWords(Unable why) => l10n.unable(why.name);
}
