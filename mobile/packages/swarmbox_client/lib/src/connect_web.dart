import 'package:web_socket_channel/web_socket_channel.dart';

import 'connect.dart';

WebSocketChannel connect(Uri uri, Map<String, String> headers) =>
    WebSocketChannel.connect(uri, protocols: bearerProtocols(headers));
