import 'package:material_ui/material_ui.dart';

/// The window's width class (Material 3's window size classes): a phone held upright is compact, a phone on its side
/// or a small tablet is medium, a tablet is expanded.
enum WidthClass { compact, medium, expanded }

/// The app's breakpoints, in logical pixels.
abstract final class Breakpoints {
  /// From here up a window is medium.
  static const double medium = 600;

  /// From here up (past 840) a window is expanded.
  static const double expanded = 840;

  /// What a phone screen's content may be wide, at most: wider windows centre it.
  static const double contentMax = 720;

  /// Under this height a window lying on its side is a phone in landscape (Material's compact height, iOS's compact
  /// vertical size class): the head and the dock shrink, and there are never two panes.
  static const double phoneLandscapeHeight = 480;

  static WidthClass widthClassOf(double width) => width > expanded
      ? WidthClass.expanded
      : width >= medium
      ? WidthClass.medium
      : WidthClass.compact;

  /// A phone on its side: wider than tall, and short.
  static bool isPhoneLandscape(Size size) => size.width > size.height && size.height < phoneLandscapeHeight;
}

/// The breakpoints read from the window ([MediaQuery]), so a widget rebuilds only when its size changes.
extension BreakpointsContext on BuildContext {
  WidthClass get widthClass => Breakpoints.widthClassOf(MediaQuery.sizeOf(this).width);

  /// A phone held on its side: the screen's chrome (head, dock) takes its compact form to leave room for content.
  bool get isPhoneLandscape => Breakpoints.isPhoneLandscape(MediaQuery.sizeOf(this));
}
