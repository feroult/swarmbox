import 'package:go_router/go_router.dart';

import 'route_probe_io.dart' if (dart.library.js_interop) 'route_probe_web.dart' as platform;

/// On the web, keeps the router's location (path and query, as `Routes` spells it) in `window.swarmboxRoute`, as it
/// changes: the screenshot walk's `["route","/sysop"]` step reads it (scripts/shots/README.md). The page's URL is not
/// enough: a screen opened by a tap is pushed, and a push does not change it. Elsewhere it does nothing. [publish]
/// replaces where the location goes (a test).
void exposeRouteOnWeb(GoRouter router, {void Function(String location) publish = platform.publishRoute}) {
  // The top route's state: a pushed screen's own location, where the configuration's uri stays the one under it.
  void update() {
    if (router.routerDelegate.currentConfiguration.isEmpty) return;
    publish(router.state.uri.toString());
  }

  router.routerDelegate.addListener(update);
  update();
}
