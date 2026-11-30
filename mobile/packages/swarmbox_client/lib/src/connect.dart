import 'package:web_socket_channel/web_socket_channel.dart';

import 'connect_io.dart' if (dart.library.js_interop) 'connect_web.dart' as platform;

/// Opens a WebSocket to [uri] with the [headers] of the link (the bearer token, the Access headers).
typedef SocketConnector = WebSocketChannel Function(Uri uri, Map<String, String> headers);

/// The platform's way: headers on native platforms; on the web, where a socket cannot carry headers, the bearer token
/// rides in `Sec-WebSocket-Protocol: swarmbox.v1, bearer.<token>` (04 §4.1).
WebSocketChannel connectSocket(Uri uri, Map<String, String> headers) => platform.connect(uri, headers);

/// The subprotocols that carry a bearer token where headers cannot (the web).
List<String> bearerProtocols(Map<String, String> headers) {
  final auth = headers.entries.where((e) => e.key.toLowerCase() == 'authorization').map((e) => e.value).firstOrNull;
  final token = auth != null && auth.startsWith('Bearer ') ? auth.substring(7) : null;
  return ['swarmbox.v1', if (token != null) 'bearer.$token'];
}
