import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/connection/box_link.dart';
import 'core/connection/demo_link.dart';
import 'features/settings/application/theme_flavor.dart';

/// The demo mode: the design's box in memory, alive, instead of a real one. `--dart-define=SB_DEMO=true`, or `?demo`
/// on the web (the phone frame passes its query through).
const _demoDefine = bool.fromEnvironment('SB_DEMO');

void main() {
  final query = Uri.base.queryParameters;
  final flavor = flavorFromQuery(query);
  final demo = _demoDefine || query.containsKey('demo');
  runApp(
    ProviderScope(
      overrides: [
        if (flavor != null) initialFlavorProvider.overrideWithValue(flavor),
        if (demo)
          boxLinkProvider.overrideWith((ref) {
            final link = DemoLink(beat: const Duration(seconds: 2));
            ref.onDispose(link.close);
            return link;
          }),
      ],
      child: const SwarmBoxApp(),
    ),
  );
}
