import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/theme/theme_flavor.dart';

void main() {
  final flavor = flavorFromQuery(Uri.base.queryParameters);
  runApp(
    ProviderScope(
      overrides: [
        if (flavor != null) initialFlavorProvider.overrideWithValue(flavor),
      ],
      child: const SwarmBoxApp(),
    ),
  );
}
