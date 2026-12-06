import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/storage/local_cache.dart';

/// A flavour the app must start with, whatever was chosen before: `main` sets it from `?theme=latte` on the web, so a
/// preview can open in either flavour. Null: the theme chosen in Settings, else the system's.
final initialFlavorProvider = Provider<SbFlavor?>((ref) => null);

/// Where the chosen theme is kept, beside the app's other device-local state: `mocha`, `latte` or `system`.
const themeFlavorKey = 'swarmbox.settings.theme_flavor.v1';

/// What Settings' Appearance offers: follow the phone's dark or light setting, or one flavour always.
enum ThemeChoice {
  system,
  mocha,
  latte;

  /// The flavour this choice always shows, or null when the system decides.
  SbFlavor? get flavor => switch (this) {
    ThemeChoice.system => null,
    ThemeChoice.mocha => SbFlavor.mocha,
    ThemeChoice.latte => SbFlavor.latte,
  };

  /// What MaterialApp shows: Latte is its light theme and Mocha its dark one.
  ThemeMode get mode => switch (this) {
    ThemeChoice.system => ThemeMode.system,
    ThemeChoice.mocha => ThemeMode.dark,
    ThemeChoice.latte => ThemeMode.light,
  };

  static ThemeChoice of(SbFlavor flavor) => switch (flavor) {
    SbFlavor.mocha => ThemeChoice.mocha,
    SbFlavor.latte => ThemeChoice.latte,
  };
}

/// The theme the app shows; Settings' Appearance chooses it, and the choice is kept across launches. A new install
/// follows the system. Later it follows the box's theme, with this as the per-device override (05-design-system.md).
final themeChoiceProvider = NotifierProvider<ThemeChoiceNotifier, ThemeChoice>(ThemeChoiceNotifier.new);

class ThemeChoiceNotifier extends Notifier<ThemeChoice> {
  /// A choice made in this run: the kept one, read a moment later, must not undo it.
  bool _chosen = false;

  @override
  ThemeChoice build() {
    final forced = ref.read(initialFlavorProvider);
    if (forced != null) return ThemeChoice.of(forced);
    unawaited(_restore());
    return ThemeChoice.system;
  }

  Future<void> _restore() async {
    final kept = themeChoiceFromName(await ref.read(localCacheStoreProvider).read(themeFlavorKey));
    if (!ref.mounted || _chosen || kept == null) return;
    state = kept;
  }

  void set(ThemeChoice choice) {
    _chosen = true;
    state = choice;
    unawaited(ref.read(localCacheStoreProvider).write(themeFlavorKey, choice.name));
  }
}

/// The flavour named by a `theme` query parameter, or null.
SbFlavor? flavorFromQuery(Map<String, String> query) => themeChoiceFromName(query['theme'])?.flavor;

/// The choice called [name] (`system`, `latte`, `mocha`), or null.
ThemeChoice? themeChoiceFromName(String? name) => switch (name) {
  'system' => ThemeChoice.system,
  'latte' => ThemeChoice.latte,
  'mocha' => ThemeChoice.mocha,
  _ => null,
};
