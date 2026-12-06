import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Brightness, ThemeMode;
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show BoxTheme;
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/connection/box_link.dart';
import '../../../core/storage/local_cache.dart';

/// A flavour the app must start with, whatever was chosen before: `main` sets it from `?theme=latte` on the web, so a
/// preview can open in either mode. Null: the mode chosen in Settings, else the system's.
final initialFlavorProvider = Provider<SbFlavor?>((ref) => null);

/// A family the app must start with, whatever was chosen before: `main` sets it from `?family=nord` on the web, so a
/// preview can open in any family. Null: the theme chosen in Settings, else the box's.
final initialFamilyProvider = Provider<SbFamily?>((ref) => null);

/// Where the chosen mode is kept, beside the app's other device-local state: `system`, `light` or `dark` (`latte` and
/// `mocha` from before the families read as light and dark).
const themeFlavorKey = 'swarmbox.settings.theme_flavor.v1';

/// Where the chosen family is kept: a family's key (`tokyo-night`), or `box` for the box's.
const themeFamilyKey = 'swarmbox.settings.theme_family.v1';

/// Settings › Appearance › Mode: follow the phone's dark or light setting, or one of them always.
enum ThemeModeChoice {
  system,
  light,
  dark;

  /// What MaterialApp shows: the family's light theme, its dark one, or the one the system asks for.
  ThemeMode get mode => switch (this) {
    ThemeModeChoice.system => ThemeMode.system,
    ThemeModeChoice.light => ThemeMode.light,
    ThemeModeChoice.dark => ThemeMode.dark,
  };

  static ThemeModeChoice of(SbFlavor flavor) =>
      flavor.brightness == Brightness.dark ? ThemeModeChoice.dark : ThemeModeChoice.light;
}

/// The mode the app shows; Settings' Appearance chooses it, and the choice is kept across launches. A new install
/// follows the system.
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeModeChoice>(ThemeModeNotifier.new);

class ThemeModeNotifier extends Notifier<ThemeModeChoice> {
  /// A choice made in this run: the kept one, read a moment later, must not undo it.
  bool _chosen = false;

  @override
  ThemeModeChoice build() {
    final forced = ref.read(initialFlavorProvider);
    if (forced != null) return ThemeModeChoice.of(forced);
    unawaited(_restore());
    return ThemeModeChoice.system;
  }

  Future<void> _restore() async {
    final kept = themeModeFromName(await ref.read(localCacheStoreProvider).read(themeFlavorKey));
    if (!ref.mounted || _chosen || kept == null) return;
    state = kept;
  }

  void set(ThemeModeChoice choice) {
    _chosen = true;
    state = choice;
    unawaited(ref.read(localCacheStoreProvider).write(themeFlavorKey, choice.name));
  }
}

/// The flavour named by a `theme` query parameter (`latte`, `mocha`, `light`, `dark`), or null.
SbFlavor? flavorFromQuery(Map<String, String> query) => switch (themeModeFromName(query['theme'])) {
  ThemeModeChoice.light => SbFlavor.latte,
  ThemeModeChoice.dark => SbFlavor.mocha,
  _ => null,
};

/// The family named by a `family` query parameter (`nord`, `rose-pine`), or null.
SbFamily? familyFromQuery(Map<String, String> query) => SbFamily.byId(query['family']);

/// The mode called [name] (`system`, `light`, `dark`; `latte` and `mocha` as before the families), or null.
ThemeModeChoice? themeModeFromName(String? name) => switch (name) {
  'system' => ThemeModeChoice.system,
  'light' || 'latte' => ThemeModeChoice.light,
  'dark' || 'mocha' => ThemeModeChoice.dark,
  _ => null,
};

/// Settings › Appearance › Theme: a family of this device's own, or null for the box's (the default).
final themeFamilyChoiceProvider = NotifierProvider<ThemeFamilyNotifier, SbFamily?>(ThemeFamilyNotifier.new);

class ThemeFamilyNotifier extends Notifier<SbFamily?> {
  bool _chosen = false;

  @override
  SbFamily? build() {
    final forced = ref.read(initialFamilyProvider);
    if (forced != null) return forced;
    unawaited(_restore());
    return null;
  }

  Future<void> _restore() async {
    final kept = await ref.read(localCacheStoreProvider).read(themeFamilyKey);
    if (!ref.mounted || _chosen || kept == null) return;
    state = SbFamily.byId(kept);
  }

  /// [family], or null for "Same as the box".
  void set(SbFamily? family) {
    _chosen = true;
    state = family;
    unawaited(ref.read(localCacheStoreProvider).write(themeFamilyKey, family?.id ?? 'box'));
  }
}

/// The family the box's people chose for the Studio and the cockpit (its `meta.theme` and `box.theme` events, m-v1
/// 1.12), live; null when the box does not say (before 1.12, the Studio bridge, no box).
final boxThemeProvider = NotifierProvider<BoxThemeNotifier, SbFamily?>(BoxThemeNotifier.new);

class BoxThemeNotifier extends Notifier<SbFamily?> {
  @override
  SbFamily? build() {
    final link = ref.watch(boxLinkProvider);
    if (link == null) return null;
    final themes = link.boxThemes.listen((t) => state = familyOf(t) ?? state);
    // Back live after a reconnection: the box's meta was read again, and may say another family.
    final statuses = link.statusChanges.listen((_) => state = familyOf(link.meta.theme) ?? state);
    ref.onDispose(() {
      unawaited(themes.cancel());
      unawaited(statuses.cancel());
    });
    return familyOf(link.meta.theme);
  }
}

/// The app's family for the box's [theme], or null for none or one this app does not know.
SbFamily? familyOf(BoxTheme? theme) => switch (theme) {
  BoxTheme.catppuccin => SbFamily.catppuccin,
  BoxTheme.purpleGlow => SbFamily.purpleGlow,
  BoxTheme.tokyoNight => SbFamily.tokyoNight,
  BoxTheme.nord => SbFamily.nord,
  BoxTheme.rosePine => SbFamily.rosePine,
  BoxTheme.unknown || null => null,
};

/// The family on screen: this device's own choice, else the box's, else Catppuccin (the Studio's default).
final shownFamilyProvider = Provider<SbFamily>(
  (ref) => ref.watch(themeFamilyChoiceProvider) ?? ref.watch(boxThemeProvider) ?? SbFamily.catppuccin,
);
