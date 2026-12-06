import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../../connection/application/connection_provider.dart';
import '../../connection/domain/connection_info.dart';
import '../../sysop/application/commands.dart' show CommandFailure;
import '../../sysop/presentation/command_words.dart';
import '../application/admin_provider.dart';

/// How long "The box is back" stays before the screen closes by itself.
const restartBackHold = Duration(milliseconds: 1200);

enum _Phase { asking, down, back, failed }

/// The restart, after its confirm and step-up: it asks the box, which answers and goes; the link drops, and the app
/// reconnects by itself. The screen follows it (restarting, waiting for the box, back) and closes once the box is back.
/// It can be left at any time: the reconnecting goes on.
class RestartScreen extends ConsumerStatefulWidget {
  const RestartScreen({super.key});

  @override
  ConsumerState<RestartScreen> createState() => _RestartScreenState();
}

class _RestartScreenState extends ConsumerState<RestartScreen> {
  var _phase = _Phase.asking;
  String? _failure;
  Timer? _close;

  @override
  void initState() {
    super.initState();
    unawaited(_restart());
  }

  @override
  void dispose() {
    _close?.cancel();
    super.dispose();
  }

  Future<void> _restart() async {
    try {
      await ref.read(adminCommandsProvider).restart();
    } on CommandFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _failure = context.failureWords(f.kind);
      });
    }
  }

  void _follow(ConnectionHealth? health) {
    if (_phase == _Phase.failed || _phase == _Phase.back) return;
    final live = health == ConnectionHealth.live;
    if (!live && _phase == _Phase.asking) {
      setState(() => _phase = _Phase.down);
    } else if (live && _phase == _Phase.down) {
      setState(() => _phase = _Phase.back);
      ref.read(hapticsProvider).notify();
      _close = Timer(restartBackHold, () {
        if (mounted && context.canPop()) context.pop();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    ref.listen(connectionInfoProvider.select((i) => i?.health), (_, health) => _follow(health));
    final (title, color) = switch (_phase) {
      _Phase.asking => (l10n.adminRestartGoing, c.accent),
      _Phase.down => (l10n.adminRestartWaiting, c.warning),
      _Phase.back => (l10n.adminRestartBack, c.success),
      _Phase.failed => (_failure ?? '', c.danger),
    };
    return ScreenFrame(
      title: l10n.adminRestart,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            key: const Key('restart-screen'),
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: switch (_phase) {
                  _Phase.back => Icon(Icons.check_circle_rounded, size: 64, color: c.success),
                  _Phase.failed => Icon(Icons.error_rounded, size: 64, color: c.danger),
                  _ => CircularProgressIndicator(strokeWidth: 4, color: color),
                },
              ),
              const SizedBox(height: 24),
              Semantics(
                liveRegion: true,
                child: Text(
                  title,
                  key: Key('restart-${_phase.name}'),
                  textAlign: TextAlign.center,
                  style: SbTheme.sans(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w700, color: c.text),
                ),
              ),
              if (_phase == _Phase.asking || _phase == _Phase.down) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.adminRestartNote,
                  textAlign: TextAlign.center,
                  style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
