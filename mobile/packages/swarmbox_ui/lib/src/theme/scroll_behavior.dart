import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Lists scroll by dragging with any pointer: touch, as on a phone, and also a mouse or a trackpad, so the web preview
/// (`phone.html`) scrolls the agents' rail as a finger would. Flutter leaves the mouse out by default.
///
/// And they scroll as the platform's own do: they bounce past their ends on iOS and macOS, and stop with Material's
/// stretch on Android and elsewhere.
class SbScrollBehavior extends MaterialScrollBehavior {
  const SbScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => physicsFor(getPlatform(context));

  /// The scroll physics of [platform].
  static ScrollPhysics physicsFor(TargetPlatform platform) => switch (platform) {
    TargetPlatform.iOS || TargetPlatform.macOS => const BouncingScrollPhysics(),
    _ => const ClampingScrollPhysics(),
  };
}
