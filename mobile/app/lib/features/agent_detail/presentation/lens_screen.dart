import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';

/// 06 · an agent's Lens, by its tab address.
class LensScreen extends StatelessWidget {
  const LensScreen({super.key, required this.agentId});

  final String agentId;

  @override
  Widget build(BuildContext context) => ScreenFrame(title: context.l10n.lensTitle(agentId));
}
