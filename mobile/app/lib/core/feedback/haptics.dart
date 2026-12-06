import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart' show SbHaptic;

import '../storage/local_cache.dart';

export 'package:swarmbox_ui/swarmbox_ui.dart' show SbHaptic, SbHapticCallback;

/// What plays a haptic on this device: the system's ([SystemHapticEngine]); a recorder in tests.
abstract interface class HapticEngine {
  /// Whether this device can be felt at all (no on the web).
  bool get available;

  void play(SbHaptic kind);
}

/// The system's haptics, through [HapticFeedback]. A notification is a heavy tap then a light one, as iOS's
/// notification feedback feels; the platform channel fails quietly where there is none.
final class SystemHapticEngine implements HapticEngine {
  const SystemHapticEngine();

  @override
  bool get available => !kIsWeb;

  @override
  void play(SbHaptic kind) {
    switch (kind) {
      case SbHaptic.selection:
        unawaited(HapticFeedback.selectionClick());
      case SbHaptic.light:
        unawaited(HapticFeedback.lightImpact());
      case SbHaptic.medium:
        unawaited(HapticFeedback.mediumImpact());
      case SbHaptic.heavy:
        unawaited(HapticFeedback.heavyImpact());
      case SbHaptic.notify:
        unawaited(HapticFeedback.heavyImpact());
        Timer(const Duration(milliseconds: 120), () => unawaited(HapticFeedback.lightImpact()));
    }
  }
}

/// The engine; tests override it with a recorder.
final hapticEngineProvider = Provider<HapticEngine>((ref) => const SystemHapticEngine());

/// Settings › Feedback's switch: haptics on (the default) or off, kept on this device.
final hapticsEnabledProvider = NotifierProvider<HapticsChoice, bool>(HapticsChoice.new);

class HapticsChoice extends Notifier<bool> {
  /// A choice made in this run: the kept one, read a moment later, must not undo it.
  bool _chosen = false;

  @override
  bool build() {
    unawaited(_restore());
    return true;
  }

  Future<void> _restore() async {
    final kept = await ref.read(localCacheStoreProvider).read(hapticsChoiceKey);
    if (!ref.mounted || _chosen || kept == null) return;
    state = kept != 'off';
  }

  void set({required bool on}) {
    _chosen = true;
    state = on;
    unawaited(ref.read(localCacheStoreProvider).write(hapticsChoiceKey, on ? 'on' : 'off'));
  }
}

/// The haptics the screens play: each call is felt only where the device can (never on the web) and while Settings'
/// switch is on. Pass [play] as a component's `onHaptic`.
final hapticsProvider = Provider<Haptics>(
  (ref) => Haptics(ref.watch(hapticEngineProvider), enabled: ref.watch(hapticsEnabledProvider)),
);

final class Haptics {
  const Haptics(this._engine, {required this.enabled});

  final HapticEngine _engine;

  /// Settings' switch.
  final bool enabled;

  /// Whether anything is felt: the switch is on and the device has haptics.
  bool get active => enabled && _engine.available;

  void play(SbHaptic kind) {
    if (active) _engine.play(kind);
  }

  void selection() => play(SbHaptic.selection);
  void light() => play(SbHaptic.light);
  void medium() => play(SbHaptic.medium);
  void heavy() => play(SbHaptic.heavy);
  void notify() => play(SbHaptic.notify);
}
