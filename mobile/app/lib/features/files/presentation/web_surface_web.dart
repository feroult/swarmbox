import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'web_surface.dart';

/// On the web build, the WebView is an `<iframe sandbox="allow-scripts">` (no same origin: it reaches nothing of the
/// app) whose document is the page itself (`srcdoc`); messages go both ways with `postMessage`.
Widget platformWebSurface(WebSurfaceSpec spec) => _FrameSurface(spec: spec);

class _FrameSurface extends StatefulWidget {
  const _FrameSurface({required this.spec});

  final WebSurfaceSpec spec;

  @override
  State<_FrameSurface> createState() => _FrameSurfaceState();
}

var _count = 0;

class _FrameSurfaceState extends State<_FrameSurface> {
  web.HTMLIFrameElement? _frame;
  final _name = 'sb-web-render-${_count++}';
  late final JSFunction _listener = _onMessage.toJS;

  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', _listener);
    _attach();
  }

  /// Only this frame's messages: the page stamps each with its frame's name ([_name]). The event's `source` (a
  /// cross-origin window) is never touched from Dart, which would read its properties and be refused.
  void _onMessage(web.MessageEvent e) {
    final data = e.data;
    if (!data.isA<JSString>()) return;
    final text = (data as JSString).toDart;
    if (!text.contains('"frame":"$_name"')) return;
    widget.spec.onMessage(text);
  }

  void _attach() => widget.spec.port.attach((m) => _frame?.contentWindow?.postMessage(m.toJS, '*'.toJS));

  void _style(web.HTMLIFrameElement f) {
    f.style
      ..border = '0'
      ..width = '100%'
      ..height = '100%'
      ..display = 'block'
      ..pointerEvents = widget.spec.interactive ? 'auto' : 'none';
  }

  @override
  void didUpdateWidget(_FrameSurface old) {
    super.didUpdateWidget(old);
    if (old.spec.port != widget.spec.port) old.spec.port.attach(null);
    _attach();
    final f = _frame;
    if (f == null) return;
    _style(f);
    if (old.spec.page != widget.spec.page) f.srcdoc = widget.spec.page.toJS;
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    widget.spec.port.attach(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (element) {
      final f = element as web.HTMLIFrameElement;
      f.setAttribute('sandbox', 'allow-scripts');
      f.name = _name;
      f.setAttribute('title', 'diagram');
      _style(f);
      f.srcdoc = widget.spec.page.toJS;
      _frame = f;
    },
  );
}
