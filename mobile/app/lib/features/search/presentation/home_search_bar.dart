import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';

/// Native search bar shown on Home: revealed by pulling down on iOS (Cupertino rounded field), or displayed in the
/// collapsing top sliver on Android (Material 3 pill).
///
/// Tapping opens the native search screen (showing recents right away); focusing with ⌘/Ctrl+K focuses this field so
/// typing immediately pushes the search screen with the typed query.
class HomeSearchBar extends StatelessWidget {
  const HomeSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onTap,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final cupertino = isCupertino(context);
    final radius = cupertino ? 10.0 : 99.0;
    final visualHeight = cupertino ? 38.0 : 44.0;

    return Semantics(
      container: true,
      textField: true,
      label: l10n.searchTitle,
      hint: l10n.searchPlaceholder,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          child: Container(
            height: visualHeight,
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: c.separator),
            ),
            alignment: Alignment.center,
            child: TextField(
              key: const Key('home-search-field'),
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.search,
              onTap: onTap,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.text),
              cursorColor: c.accent,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: cupertino ? 10 : 14, vertical: cupertino ? 8 : 10),
                prefixIcon: Padding(
                  padding: EdgeInsets.only(left: cupertino ? 10 : 14, right: 8),
                  child: Icon(Icons.search_rounded, size: 19, color: c.textMuted),
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                hintText: l10n.searchPlaceholder,
                hintStyle: SbTheme.sans(fontSize: 14.5, height: 20 / 14.5, color: c.textDim),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
