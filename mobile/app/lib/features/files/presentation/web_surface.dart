import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'web_surface_native.dart' if (dart.library.js_interop) 'web_surface_web.dart' as platform;

/// One page for the app's WebView to draw ([webRenderPage]), and the way its messages come back.
final class WebSurfaceSpec {
  const WebSurfaceSpec({
    required this.page,
    required this.interactive,
    required this.background,
    required this.onMessage,
    required this.port,
  });

  /// The whole page, loaded as a string (never from an address).
  final String page;

  /// Whether the page takes the touches (pinch, pan, scroll); when not, it is a picture in a list.
  final bool interactive;
  final Color background;

  /// A message of the page (JSON text).
  final void Function(String message) onMessage;

  /// The way to send the page a message (`export`).
  final WebSurfacePort port;
}

/// Sends a message to the page on screen; nothing before the surface is attached.
final class WebSurfacePort {
  void Function(String message)? _send;

  // ignore: use_setters_to_change_properties
  void attach(void Function(String message)? send) => _send = send;

  void send(String message) => _send?.call(message);
}

/// What draws a [WebSurfaceSpec]: on a phone the platform's WebView (`webview_flutter`: WKWebView, Android WebView),
/// on the web build a sandboxed `<iframe>`. Tests put a stand-in here.
typedef WebSurfaceBuilder = Widget Function(WebSurfaceSpec spec);

final webSurfaceProvider = Provider<WebSurfaceBuilder>((ref) => platform.platformWebSurface);
