import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/terminal_links.dart';

/// A link's place in the text the rows make joined by `\n`: UTF-16 offsets, [end] exclusive.
typedef LinkRange = ({int start, int end, TerminalLink link});

/// A link under a finger, and where it is drawn (global coordinates: the share sheet is anchored to it on an iPad).
typedef LinkHit = ({TerminalLink link, Rect rect});

/// Where each piece of [links] lies in the text of [rows] joined by `\n`.
List<LinkRange> linkRanges(List<String> rows, List<RowLink> links) {
  final at = <int>[];
  var offset = 0;
  for (final r in rows) {
    at.add(offset);
    offset += r.length + 1;
  }
  return [
    for (final l in links)
      if (l.row < at.length) (start: at[l.row] + l.start, end: at[l.row] + l.end, link: l.link),
  ];
}

/// The link under [global] in the text drawn by [text] (the context of a `Text`, or of a widget that only wraps one):
/// the glyphs of a link, a little taller to be easy to hit, not merely the nearest character.
LinkHit? linkAt(BuildContext? text, Offset global, List<LinkRange> ranges) {
  if (ranges.isEmpty) return null;
  final paragraph = _paragraph(text?.findRenderObject());
  if (paragraph == null || !paragraph.attached) return null;
  final local = paragraph.globalToLocal(global);
  final pos = paragraph.getPositionForOffset(local).offset;
  for (final r in ranges) {
    if (pos < r.start || pos > r.end) continue;
    final boxes = paragraph.getBoxesForSelection(TextSelection(baseOffset: r.start, extentOffset: r.end));
    for (final b in boxes) {
      final rect = b.toRect();
      if (rect.inflate(4).contains(local)) {
        return (link: r.link, rect: MatrixUtils.transformRect(paragraph.getTransformTo(null), rect));
      }
    }
  }
  return null;
}

/// The paragraph [o] is, or the first under it (a `Text` in a selection area is wrapped in a mouse region).
RenderParagraph? _paragraph(RenderObject? o) {
  if (o == null || o is RenderParagraph) return o as RenderParagraph?;
  RenderParagraph? found;
  o.visitChildren((child) => found ??= _paragraph(child));
  return found;
}

/// [line]'s link pieces as code point ranges (the terminal's runs count code points; the links, UTF-16 units).
List<(int, int, TerminalLink)> runeRanges(String line, Iterable<RowLink> links) => [
  for (final l in links)
    (
      line.substring(0, l.start).runes.length,
      line.substring(0, l.end.clamp(l.start, line.length)).runes.length,
      l.link,
    ),
];

/// How a link is drawn: underlined, in [color]; [pressed], on a tint of it (a finger is on it).
TextStyle linkStyle(Color color, {bool pressed = false}) => TextStyle(
  color: color,
  decoration: TextDecoration.underline,
  decorationColor: color,
  backgroundColor: pressed ? color.withValues(alpha: 0.24) : null,
);

/// The gestures of a text with links, over [child]: a long press that starts on a link goes to [onLongPress] (and
/// wins over the text selection's own); one that starts elsewhere is not taken, so the system selection starts as
/// usual. [onPress] says which link a finger is down on (null when it lifts or leaves), for the pressed state.
class LinkGestures extends StatelessWidget {
  const LinkGestures({
    super.key,
    required this.hit,
    required this.onLongPress,
    required this.onPress,
    required this.child,
  });

  final LinkHit? Function(Offset global) hit;
  final ValueChanged<LinkHit> onLongPress;
  final ValueChanged<TerminalLink?> onPress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Offset? down;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        down = e.position;
        onPress(hit(e.position)?.link);
      },
      onPointerMove: (e) {
        final from = down;
        if (from != null && (e.position - from).distance > 12) onPress(null);
      },
      onPointerUp: (_) => onPress(null),
      onPointerCancel: (_) => onPress(null),
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          _LinkLongPress: GestureRecognizerFactoryWithHandlers<_LinkLongPress>(() => _LinkLongPress(hit), (r) {
            r
              ..hit = hit
              ..onLongPressStart = (d) {
                final h = hit(d.globalPosition);
                onPress(null);
                if (h != null) onLongPress(h);
              };
          }),
        },
        child: child,
      ),
    );
  }
}

/// A long press that only competes when it starts on a link.
class _LinkLongPress extends LongPressGestureRecognizer {
  _LinkLongPress(this.hit);

  LinkHit? Function(Offset global) hit;

  @override
  bool isPointerAllowed(PointerDownEvent event) => hit(event.position) != null && super.isPointerAllowed(event);
}
