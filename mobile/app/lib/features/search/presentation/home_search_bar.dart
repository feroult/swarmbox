import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';

/// Home's search field, in the platform's idiom: on iOS the rounded field above the list, out of sight until the list
/// is pulled down (as Mail and Files have it); on Android the pill in the head that floats back as the list scrolls up.
///
/// At rest it is one control, not a text field: a tap (or ⌘K on a hardware keyboard) pushes the search screen, whose
/// own field has the keyboard. So home's list never holds a text field that a scroll or a test meets first.
class HomeSearchBar extends StatelessWidget {
  const HomeSearchBar({super.key, required this.onTap});

  final VoidCallback onTap;

  /// The field's height, as drawn.
  static const fieldHeight = 36.0;

  /// The height it takes and answers a tap in: the field and 6 above and below (a 48 px target).
  static const height = 48.0;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final cupertino = isCupertino(context);
    final radius = BorderRadius.circular(cupertino ? 10 : fieldHeight / 2);
    return Semantics(
      container: true,
      button: true,
      identifier: 'search.field',
      label: l10n.searchTitle,
      hint: l10n.searchPlaceholder,
      onTap: onTap,
      excludeSemantics: true, // one node: its label and hint, not the placeholder read again
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: (height - fieldHeight) / 2),
          child: Material(
            color: cupertino ? c.surfaceRaised : c.surface,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: cupertino ? BorderSide.none : BorderSide(color: c.separator),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('home-search-field'),
              onTap: onTap,
              child: SizedBox(
                height: fieldHeight,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: cupertino ? 8 : 14),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 19, color: c.textMuted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l10n.searchPlaceholder,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.sans(fontSize: 16, height: 22 / 16, color: c.textDim),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
