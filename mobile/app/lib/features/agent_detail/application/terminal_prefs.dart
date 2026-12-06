import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_cache.dart';

/// Where the terminal's font size is kept, per device, beside the app's other local preferences.
const terminalFontSizeKey = 'swarmbox.terminal.font_size.v1';

/// The default terminal text size: mono 12 on 17, matching the Lens preview.
const defaultTerminalFontSize = 12.0;

/// The narrowest and widest sizes a pinch on the terminal reaches (1 pt steps).
const minTerminalFontSize = 8.0;
const maxTerminalFontSize = 24.0;

/// Line height as a multiple of the font size (17 / 12, matching the terminal's default rhythm).
const terminalLineHeightRatio = 17.0 / 12.0;

/// Clamps [size] to the allowed integer point steps.
double clampTerminalFontSize(double size) => size.roundToDouble().clamp(minTerminalFontSize, maxTerminalFontSize);

/// Parses a persisted font size string, or null when missing or malformed.
double? parseTerminalFontSize(String? raw) {
  if (raw == null) return null;
  final parsed = double.tryParse(raw.trim());
  if (parsed == null || parsed.isNaN || parsed.isInfinite) return null;
  return clampTerminalFontSize(parsed);
}

/// The terminal's font size in logical points; pinched on the terminal, saved per device, and reset by a two-finger
/// double-tap. Changing it recalculates the terminal's columns and rows, which resizes the PTY.
final terminalFontSizeProvider = NotifierProvider<TerminalFontSizeNotifier, double>(TerminalFontSizeNotifier.new);

class TerminalFontSizeNotifier extends Notifier<double> {
  /// A size chosen in this run: the kept one, read a moment later, must not undo it.
  bool _chosen = false;

  @override
  double build() {
    unawaited(_restore());
    return defaultTerminalFontSize;
  }

  Future<void> _restore() async {
    final kept = parseTerminalFontSize(await ref.read(localCacheStoreProvider).read(terminalFontSizeKey));
    if (!ref.mounted || _chosen || kept == null) return;
    state = kept;
  }

  /// Sets the terminal's font size (clamped to integer steps in `[minTerminalFontSize, maxTerminalFontSize]`) and
  /// saves it on this device. Returns true when the size actually changed.
  bool set(double size) {
    final next = clampTerminalFontSize(size);
    _chosen = true;
    final changed = next != state;
    state = next;
    unawaited(ref.read(localCacheStoreProvider).write(terminalFontSizeKey, next.toInt().toString()));
    return changed;
  }

  /// Resets the terminal's font size to [defaultTerminalFontSize].
  bool reset() => set(defaultTerminalFontSize);
}
