import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context) => ScreenFrame(title: context.l10n.activityTitle);
}
