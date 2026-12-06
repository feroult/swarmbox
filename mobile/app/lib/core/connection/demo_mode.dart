import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'demo_link.dart';

/// Whether the app shows the demo box now: Connect's "Try the demo box", or `?demo` at start (main.dart). While it is
/// on, [boxLinkProvider] is the demo box, whatever box is paired; leaving it returns to that box, or to Connect.
final demoModeProvider = NotifierProvider<DemoSwitch, bool>(DemoSwitch.new);

/// The demo mode at start: true with `?demo` or `SB_DEMO` (main.dart).
final initialDemoProvider = Provider<bool>((_) => false);

/// Makes the demo box when the demo starts: by default the story a store reviewer can follow (Connect's "Try the
/// demo box", M80), on a beat; main.dart passes what `?demo=<mode>` names instead.
final demoLinkFactoryProvider = Provider<DemoLink Function()>(
  (_) =>
      () => DemoLink.story(beat: const Duration(seconds: 2)),
);

/// The demo on or off (which demo box it is, `DemoMode`, is the factory's: demo_link.dart).
class DemoSwitch extends Notifier<bool> {
  @override
  bool build() => ref.read(initialDemoProvider);

  void enter() => state = true;

  void leave() => state = false;
}
