import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// The theme the app starts with: Mocha, the Studio's default. `main` sets it
/// from `?theme=latte` on the web, so a preview can open in either flavour.
final initialFlavorProvider = Provider<SbFlavor>((ref) => SbFlavor.mocha);

/// The theme the app shows; Settings' Appearance chooses it.
///
/// Not kept across launches yet; later it follows the box's theme, with a
/// per-device override in settings (05-design-system.md).
final themeFlavorProvider = NotifierProvider<ThemeFlavor, SbFlavor>(ThemeFlavor.new);

class ThemeFlavor extends Notifier<SbFlavor> {
  @override
  SbFlavor build() => ref.read(initialFlavorProvider);

  void toggle() => state = state.other;

  void set(SbFlavor flavor) => state = flavor;
}

/// The flavour named by a `theme` query parameter, or null.
SbFlavor? flavorFromQuery(Map<String, String> query) => switch (query['theme']) {
  'latte' => SbFlavor.latte,
  'mocha' => SbFlavor.mocha,
  _ => null,
};
