import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import 'screen_frame.dart';

/// A path the app does not know (an old deep link): say so, with the way back to the sysop.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key, required this.location});

  final String location;

  @override
  Widget build(BuildContext context) => ScreenFrame(
    title: context.l10n.notFoundTitle,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(location, style: SbTheme.mono(fontSize: 11.5, color: SbColors.of(context).textDim)),
    ),
  );
}
