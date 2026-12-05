import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/storage/local_cache.dart';

/// A flavour the app must start with, whatever was chosen before: `main` sets it from `?theme=latte` on the web, so a
/// preview can open in either flavour. Null: the flavour chosen in Settings, else Mocha (the Studio's default).
final initialFlavorProvider = Provider<SbFlavor?>((ref) => null);

/// Where the chosen flavour is kept, beside the app's other device-local state.
const themeFlavorKey = 'swarmbox.settings.theme_flavor.v1';

/// The theme the app shows; Settings' Appearance chooses it, and the choice is kept across launches. Later it follows
/// the box's theme, with this as the per-device override (05-design-system.md).
final themeFlavorProvider = NotifierProvider<ThemeFlavor, SbFlavor>(ThemeFlavor.new);

class ThemeFlavor extends Notifier<SbFlavor> {
  /// A choice made in this run: the kept one, read a moment later, must not undo it.
  bool _chosen = false;

  @override
  SbFlavor build() {
    final forced = ref.read(initialFlavorProvider);
    if (forced != null) return forced;
    unawaited(_restore());
    return SbFlavor.mocha;
  }

  Future<void> _restore() async {
    final kept = flavorFromName(await ref.read(localCacheStoreProvider).read(themeFlavorKey));
    if (!ref.mounted || _chosen || kept == null) return;
    state = kept;
  }

  void toggle() => set(state.other);

  void set(SbFlavor flavor) {
    _chosen = true;
    state = flavor;
    unawaited(ref.read(localCacheStoreProvider).write(themeFlavorKey, flavor.name));
  }
}

/// The flavour named by a `theme` query parameter, or null.
SbFlavor? flavorFromQuery(Map<String, String> query) => flavorFromName(query['theme']);

/// The flavour called [name] (`latte`, `mocha`), or null.
SbFlavor? flavorFromName(String? name) => switch (name) {
  'latte' => SbFlavor.latte,
  'mocha' => SbFlavor.mocha,
  _ => null,
};
