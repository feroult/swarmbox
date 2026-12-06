import 'dart:async';
import 'dart:io';

import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

/// The design's fake box behind `/m/v1` on 127.0.0.1, for the web app to pair with (the screenshots of what only a
/// paired box shows: its administration, a restart that drops the link and comes back). From `mobile/`:
///
///     dart run packages/swarmbox_testing/bin/serve.dart [PORT]
///
/// Pairing needs no code; it answers another origin (the web build on its own port). It prints its root, then runs
/// until it is stopped (Ctrl-C, or a signal to its PID).
Future<void> main(List<String> args) async {
  final port = args.isEmpty ? 0 : int.parse(args.first);
  final server = await FakeBoxServer.start(FakeBox.design(), port: port)
    ..auth = true
    ..cors = true;
  stdout.writeln('fake-box: ${server.base}');
  final stop = Completer<void>();
  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) {
      if (!stop.isCompleted) stop.complete();
    });
  }
  await stop.future;
  await server.close();
  server.box.close();
  exit(0);
}
