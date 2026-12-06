import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';

/// The way into Previews from a grouped list (Settings › This box; the Box hub later): one row that pushes the screen.
/// Shown only when the box serves previews (`previewsAvailableProvider`).
class PreviewsEntry extends StatelessWidget {
  const PreviewsEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return SetRow(
      key: const Key('to-previews'),
      label: context.l10n.previewsSettingsRow,
      leading: Icon(Icons.web_rounded, size: 18, color: c.textMuted),
      onTap: () => context.push(Routes.previews),
    );
  }
}
