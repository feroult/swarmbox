/// The app's client of the box's Mobile API `/m/v1`: REST ([BoxApi]) and the events socket ([EventSocket]),
/// reconnecting with backoff and resuming from the last seq. Pure Dart: no Flutter; the socket works on the web too.
library;

export 'src/access_gate.dart';
export 'src/backoff.dart';
export 'src/box_api.dart';
export 'src/box_session.dart';
export 'src/command_signer.dart';
export 'src/connect.dart' show SocketConnector, bearerProtocols, connectSocket;
export 'src/device_key.dart';
export 'src/errors.dart';
export 'src/event_socket.dart';
export 'src/terminal_socket.dart';
export 'src/studio/studio_feed.dart';
export 'src/studio/studio_snapshot.dart';
