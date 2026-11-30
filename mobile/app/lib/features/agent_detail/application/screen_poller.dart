import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_link.dart';
import '../domain/lens.dart';

/// How often the Lens reads the screen while it is seen (sysop-first-design §3.9).
const lensScreenEvery = Duration(seconds: 2);

/// How many lines of the screen the Lens asks for (the box gives 200 at most).
const lensScreenLines = 120;

/// A tab's screen, read every [lensScreenEvery] with `?since=` (a `304` changes nothing) while [ScreenPoller.watch] is
/// on: the Lens turns it on while it is the screen in front and the app is in the foreground, and off otherwise.
final screenProvider = NotifierProvider.autoDispose.family<ScreenPoller, ScreenText, String>(ScreenPoller.new);

class ScreenPoller extends Notifier<ScreenText> {
  ScreenPoller(this.agentId);

  final String agentId;
  Timer? _timer;
  String? _sig;
  bool _reading = false;

  /// Whether it reads now.
  bool get watching => _timer != null;

  @override
  ScreenText build() {
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });
    return const ScreenText();
  }

  /// Reads now and every [lensScreenEvery] ([on]), or stops.
  void watch({required bool on}) {
    if (on == watching) return;
    if (!on) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer = Timer.periodic(lensScreenEvery, (_) => unawaited(_read()));
    unawaited(_read());
  }

  Future<void> _read() async {
    final link = ref.read(boxLinkProvider);
    if (link == null || _reading) return;
    _reading = true;
    try {
      final screen = await link.screen(agentId, lines: lensScreenLines, since: _sig);
      if (!ref.mounted) return;
      if (screen == null) {
        if (state.failed) state = ScreenText(lines: state.lines, loaded: state.loaded, altScreen: state.altScreen);
        return;
      }
      _sig = screen.sig;
      state = ScreenText(lines: screen.lines, loaded: true, altScreen: screen.altScreen);
    } on LinkRefusal {
      if (ref.mounted) {
        state = ScreenText(lines: state.lines, loaded: state.loaded, failed: true, altScreen: state.altScreen);
      }
    } finally {
      _reading = false;
    }
  }
}
