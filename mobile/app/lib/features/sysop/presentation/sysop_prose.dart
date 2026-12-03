import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// The sysop's words, which come as light Markdown: paragraphs, `- ` lists, `#` heads, ``` blocks, and inline
/// **bold** and `code`. Shown as prose (the gold prototype's `.sum-txt`, bold as `strong`), never as raw marks.
class SysopProse extends StatelessWidget {
  const SysopProse(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  static final _inline = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
  static final _bullet = RegExp(r'^\s*[-*•]\s+');
  static final _numbered = RegExp(r'^\s*(\d+)[.)]\s+');
  static final _head = RegExp(r'^\s*#{1,6}\s+');

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final blocks = <Widget>[];
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (line.trimLeft().startsWith('```')) {
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
          code.add(lines[i++]);
        }
        i++; // the closing fence
        if (blocks.isNotEmpty && blocks.last is! SizedBox) blocks.add(const SizedBox(height: 6));
        blocks.add(
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.separator),
            ),
            child: Text(
              code.join('\n'),
              style: SbTheme.mono(fontSize: 12, height: 17 / 12, color: c.text),
            ),
          ),
        );
        continue;
      }
      i++;
      if (line.trim().isEmpty) {
        if (blocks.isNotEmpty && blocks.last is! SizedBox) blocks.add(const SizedBox(height: 8));
        continue;
      }
      if (_head.hasMatch(line)) {
        if (blocks.isNotEmpty && blocks.last is! SizedBox) blocks.add(const SizedBox(height: 10));
        blocks.add(
          Text.rich(
            _spans(line.replaceFirst(_head, ''), c),
            style: style.copyWith(fontSize: (style.fontSize ?? 15) + 1, fontWeight: FontWeight.w700, color: c.text),
          ),
        );
        continue;
      }
      final bullet = _bullet.firstMatch(line);
      final number = _numbered.firstMatch(line);
      if (bullet != null || number != null) {
        final mark = bullet != null ? '•' : '${number!.group(1)}.';
        final rest = line.substring((bullet ?? number)!.end);
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 18,
                  child: Text(mark, style: style.copyWith(color: c.textDim)),
                ),
                Expanded(child: Text.rich(_spans(rest, c), style: style)),
              ],
            ),
          ),
        );
        continue;
      }
      if (blocks.isNotEmpty && blocks.last is! SizedBox) blocks.add(const SizedBox(height: 4));
      blocks.add(Text.rich(_spans(line, c), style: style));
    }
    while (blocks.isNotEmpty && blocks.last is SizedBox) {
      blocks.removeLast();
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: blocks);
  }

  TextSpan _spans(String s, SbColors c) {
    final out = <InlineSpan>[];
    var at = 0;
    for (final m in _inline.allMatches(s)) {
      if (m.start > at) out.add(TextSpan(text: s.substring(at, m.start)));
      if (m.group(1) != null) {
        out.add(
          TextSpan(
            text: m.group(1),
            style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
          ),
        );
      } else {
        out.add(
          TextSpan(
            text: m.group(2),
            style: SbTheme.mono(
              fontSize: (style.fontSize ?? 14) - 1.5,
              color: c.text,
            ).copyWith(backgroundColor: c.surfaceRaised),
          ),
        );
      }
      at = m.end;
    }
    if (at < s.length) out.add(TextSpan(text: s.substring(at)));
    return TextSpan(children: out);
  }
}
