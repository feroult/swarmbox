import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/layout/adaptive_scaffold.dart';
import 'back_to_sysop.dart';

/// The head of every screen opened from the sysop (design.css `.list-head`): Back, the title in mono 15/20 · 700, what
/// it holds in mono 11 after it, and an action on the right. 56 high, taller with larger text, never cut.
class ScreenHead extends StatelessWidget {
  const ScreenHead({super.key, required this.title, this.after = const [], this.trailing, this.titleKey});

  final String title;

  /// What follows the title on its line (`agy · tab 2`, `devbox · 2 busy`), each in its own style.
  final List<InlineSpan> after;
  final Widget? trailing;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: EdgeInsets.fromLTRB(4, 4, trailing == null ? 16 : 2, 4),
        child: Row(
          children: [
            const BackToSysop(),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title, // .name: mono 15/20 · 700
                    key: titleKey,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.mono(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w700, color: c.text),
                  ),
                  if (after.isNotEmpty)
                    Text.rich(
                      TextSpan(
                        style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim), // .kind
                        children: after,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// A screen opened from the sysop: its head ([ScreenHead]) and its body, capped and centred on wide windows and kept
/// above the keyboard ([AdaptiveScaffold]).
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({super.key, required this.title, this.after = const [], this.child});

  final String title;
  final List<InlineSpan> after;
  final Widget? child;

  @override
  Widget build(BuildContext context) => AdaptiveScaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHead(title: title, after: after),
        Expanded(child: child ?? const SizedBox.shrink()),
      ],
    ),
  );
}
