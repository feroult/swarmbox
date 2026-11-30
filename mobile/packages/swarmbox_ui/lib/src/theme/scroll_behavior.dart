import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Lists scroll by dragging with any pointer: touch, as on a phone, and also a mouse or a trackpad, so the web preview
/// (`phone.html`) scrolls the agents' rail as a finger would. Flutter leaves the mouse out by default.
class SbScrollBehavior extends MaterialScrollBehavior {
  const SbScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}
