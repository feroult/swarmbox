import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'web_surface.dart';

/// The platform's WebView (WKWebView on iOS, the system WebView on Android), the app's only one: the page loaded as a
/// string, JavaScript on for the page's own scripts, every navigation refused (a link reaches the app as a message),
/// nothing fetched (the page's policy).
Widget platformWebSurface(WebSurfaceSpec spec) => _NativeSurface(spec: spec);

class _NativeSurface extends StatefulWidget {
  const _NativeSurface({required this.spec});

  final WebSurfaceSpec spec;

  @override
  State<_NativeSurface> createState() => _NativeSurfaceState();
}

class _NativeSurfaceState extends State<_NativeSurface> {
  late final WebViewController _web;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(widget.spec.background)
      ..enableZoom(widget.spec.interactive)
      ..addJavaScriptChannel('SbHost', onMessageReceived: (m) => widget.spec.onMessage(m.message))
      ..setNavigationDelegate(
        NavigationDelegate(
          // The page itself (a string: `about:blank`, its sandboxed frame `about:srcdoc`); anything else is refused.
          onNavigationRequest: (r) => r.url.startsWith('about:') || r.url.startsWith('data:')
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      )
      ..loadHtmlString(widget.spec.page);
    _attach();
  }

  void _attach() =>
      widget.spec.port.attach((m) => _web.runJavaScript('window.sbReceive && window.sbReceive(${jsonEncode(m)})'));

  @override
  void didUpdateWidget(_NativeSurface old) {
    super.didUpdateWidget(old);
    if (old.spec.port != widget.spec.port) old.spec.port.attach(null);
    _attach();
    if (old.spec.page != widget.spec.page) _web.loadHtmlString(widget.spec.page);
    if (old.spec.background != widget.spec.background) _web.setBackgroundColor(widget.spec.background);
  }

  @override
  void dispose() {
    widget.spec.port.attach(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(
    controller: _web,
    // Full screen, the page takes every touch (pinch, pan, its own scroll); in a list it takes none.
    gestureRecognizers: widget.spec.interactive
        ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
        : const <Factory<OneSequenceGestureRecognizer>>{},
  );
}
