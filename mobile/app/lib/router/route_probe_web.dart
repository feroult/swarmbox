import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// `window.swarmboxRoute` is [location].
void publishRoute(String location) => globalContext['swarmboxRoute'] = location.toJS;
