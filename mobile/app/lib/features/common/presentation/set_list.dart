import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// `.set-h`: a section's label, mono 10.5 · +0.1em, dim; 20 above, 8 below, on the 16 gutter.
class SetHead extends StatelessWidget {
  const SetHead(this.label, {super.key, this.first = false});

  final String label;

  /// The first section of a screen: 8 above, not 20.
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, first ? 8 : 20, 16, 8),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: SbTheme.mono(
            fontSize: 10.5,
            height: 14 / 10.5,
            color: SbColors.of(context).textDim,
          ).copyWith(letterSpacing: 1.05),
        ),
      ),
    ),
  );
}

/// A group's footer, as a grouped list has it: what the rows above mean, mono 11/16, dim, under the group on the rows'
/// text start (16 + 14), 8 below the group. [first] when there is no group above it (it sits under its head).
class SetFoot extends StatelessWidget {
  const SetFoot(this.text, {super.key, this.first = false});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(30, first ? 0 : 8, 30, 0),
    child: Text(
      text,
      style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: SbColors.of(context).textDim),
    ),
  );
}

/// `.set`: rows on one raised surface, radius 14, 16 from the sides, a hairline between rows from the text's start.
class SetGroup extends StatelessWidget {
  const SetGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Material(
          color: c.surfaceRaised,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, row) in children.indexed) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: Container(height: 1, color: c.separator),
                  ),
                row,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// `.set-row`: 48 high (taller with its second line or larger text), the label in sans 15, the value in mono 12 dim on
/// the right, a chevron when it opens something.
class SetRow extends StatelessWidget {
  const SetRow({
    super.key,
    required this.label,
    this.value,
    this.detail,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.labelColor,
    this.semanticsLabel,
    this.chevron,
    this.trailingWords,
  });

  final String label;

  /// On the right, mono 12, dim (selectable when the row does nothing).
  final String? value;

  /// A second line under the label: mono 11/16, dim.
  final String? detail;
  final Widget? leading;

  /// In place of the value.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// A long press: the row's context action (copy its value), beside or instead of [onTap].
  final VoidCallback? onLongPress;
  final Color? labelColor;
  final String? semanticsLabel;

  /// Whether a chevron says the row opens something; by default when it has [onTap].
  final bool? chevron;

  /// Whether [trailing] is words (a state, a badge), which at the largest text sizes go under the label rather than
  /// squeeze it; by default when [trailing] is a [Text]. A switch or a check stays beside it.
  final bool? trailingWords;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    // At the largest text sizes the value goes under the label, as the phone's own lists do, so neither is broken
    // mid-word; so do trailing words (M24).
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final stacked = value != null && this.detail == null && trailing == null && large;
    final detail = stacked ? value : this.detail;
    final sideValue = stacked ? null : value;
    final under = large && trailing != null && (trailingWords ?? trailing is Text);
    final side = under ? null : trailing;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, detail == null ? 12 : 10, 14, detail == null ? 12 : 10),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: labelColor ?? c.text),
                  ),
                  if (detail != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        detail,
                        style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                      ),
                    ),
                  if (under) Padding(padding: const EdgeInsets.only(top: 4), child: trailing),
                ],
              ),
            ),
            if (side != null)
              side
            else if (trailing == null && sideValue != null) ...[
              const SizedBox(width: 12),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    sideValue,
                    textAlign: TextAlign.end,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: c.textDim),
                  ),
                ),
              ),
            ],
            if (chevron ?? onTap != null) ...[const SizedBox(width: 6), SbIcon('chev-right', color: c.textDim)],
          ],
        ),
      ),
    );
    if (onTap == null && onLongPress == null) {
      return Semantics(container: true, label: semanticsLabel, child: row);
    }
    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticsLabel,
      // The label stands for the row's words; the InkWell keeps its tap (excludeSemantics here would drop it).
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: semanticsLabel != null ? ExcludeSemantics(child: row) : row,
      ),
    );
  }
}
