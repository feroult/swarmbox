import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'back_to_sysop.dart';

/// A screen opened from the sysop: Back, a title, and its body. The screens of wave 2 replace the bodies one by one
/// (mobile/docs/plan.md).
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({super.key, required this.title, this.child});

  final String title;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 8),
              child: Row(
                children: [
                  const BackToSysop(),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      title, // a screen title: sans 16 · 600
                      style: SbTheme.sans(fontSize: 16, fontWeight: FontWeight.w600, color: c.text),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: child ?? const SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}
