import 'package:material_ui/material_ui.dart';

import 'breakpoints.dart';

/// A phone screen's content on any window: as wide as the window up to [Breakpoints.contentMax], centred past it, so
/// a tablet or a phone on its side shows the phone's column instead of stretching it (mobile plan §2 flaws 3 and 5).
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = Breakpoints.contentMax});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // The height constraints as they came (tight stays tight); only the width is capped. The same tree at every
      // width, so turning the phone keeps the state below (a field's focus, a list's scroll).
      final width = box.maxWidth < maxWidth ? box.maxWidth : maxWidth;
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: box.copyWith(minWidth: width, maxWidth: width),
          child: child,
        ),
      );
    },
  );
}

/// [SafeArea] with the content capped and centred ([ContentWidth]): what a screen's `Scaffold(body: …)` holds.
class AdaptiveSafeArea extends StatelessWidget {
  const AdaptiveSafeArea({super.key, required this.child, this.bottom = true, this.top = true});

  final Widget child;
  final bool bottom;
  final bool top;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: top,
    bottom: bottom,
    child: ContentWidth(child: child),
  );
}

/// The frame of every screen: a [Scaffold] whose body keeps clear of the system's insets ([SafeArea]) and of the
/// keyboard (the body shrinks by `viewInsets`, so the focused field and the dock stay above it), with the content
/// capped at [Breakpoints.contentMax] and centred on medium and expanded windows. [fullWidth] lets a screen whose
/// content gains from the width (the terminal, a picture) take all of it.
class AdaptiveScaffold extends StatelessWidget {
  const AdaptiveScaffold({
    super.key,
    required this.body,
    this.fullWidth = false,
    this.backgroundColor,
    this.safeBottom = true,
  });

  final Widget body;
  final bool fullWidth;
  final Color? backgroundColor;

  /// False when the body pads the bottom inset itself (a list that scrolls under the home indicator).
  final bool safeBottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: backgroundColor,
    resizeToAvoidBottomInset: true,
    body: fullWidth ? SafeArea(bottom: safeBottom, child: body) : AdaptiveSafeArea(bottom: safeBottom, child: body),
  );
}
