import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../agent_detail/domain/terminal_links.dart';
import '../../agent_detail/presentation/terminal_link_hits.dart';
import '../../sysop/application/tab_refs_provider.dart';
import '../../sysop/domain/tab_refs.dart';
import 'link_sheet.dart';

/// One line of the sysop's words, or of a tab's summary, with what it names made usable: tab references as chips
/// (the tab's sprite and name; a tap opens its Lens; dimmed when the tab is gone), paths and web addresses as links (a
/// tap does the obvious thing, a long press gives their action sheet, as in the terminal), `code` and **bold** drawn,
/// and test results ("24 passed", "3 failed") in quiet colours.
///
/// [cwd] resolves relative paths (the tab's folder); [agentId] is the tab a path is told to the sysop about; the tab
/// [self] names is left as words (a Lens does not link to itself).
class LinkedText extends ConsumerStatefulWidget {
  const LinkedText(this.text, {super.key, required this.style, this.cwd, this.agentId, this.self});

  final String text;
  final TextStyle style;
  final String? cwd;
  final String? agentId;
  final String? self;

  @override
  ConsumerState<LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends ConsumerState<LinkedText> {
  final _recognizers = <TapGestureRecognizer>[];
  final _text = GlobalKey();
  List<LinkRange> _ranges = const [];
  TerminalLink? _pressed;

  @override
  void dispose() {
    _keep(0);
    super.dispose();
  }

  /// Keeps the first [n] recognizers and lets the rest go. They are reused from one build to the next, so the pressed
  /// state's rebuild does not take a tap's recognizer away while a finger is on it.
  void _keep(int n) {
    while (_recognizers.length > n) {
      _recognizers.removeLast().dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final tabs = ref.watch(refTabsProvider).where((t) => t.address != widget.self).toList();
    final base = widget.style;
    final mono = SbTheme.mono(fontSize: (base.fontSize ?? 14) - 1.5, color: c.text);
    var used = 0;
    final ranges = <LinkRange>[];
    final spans = <InlineSpan>[];
    var offset = 0;

    void plain(String s, TextStyle style) {
      if (s.isEmpty) return;
      spans.add(TextSpan(text: s, style: style));
      offset += s.length;
    }

    // [shown] as a link to [l]: a tap does the obvious thing (M05), a long press is [LinkGestures]'.
    void link(String shown, TerminalLink l, TextStyle style) {
      if (used == _recognizers.length) _recognizers.add(TapGestureRecognizer());
      final r = _recognizers[used++]
        ..onTap = () => unawaited(tapLink(context, l, cwd: widget.cwd, agentId: widget.agentId));
      spans.add(
        TextSpan(
          text: shown,
          style: style.merge(linkStyle(c.accent, pressed: l == _pressed)),
          recognizer: r,
        ),
      );
      ranges.add((start: offset, end: offset + shown.length, link: l));
      offset += shown.length;
    }

    // [s] in [style], its paths and web addresses as links.
    void words(String s, TextStyle style) {
      var at = 0;
      for (final m in extractLinks(s)) {
        plain(s.substring(at, m.start), style);
        link(s.substring(m.start, m.end), m.link, style);
        at = m.end;
      }
      plain(s.substring(at), style);
    }

    // `code`: a link when it is one path or address and nothing else, otherwise mono on a soft well.
    void code(String s) {
      final found = extractLinks(s);
      if (found.length == 1 && found.single.link.text == s.trim()) {
        final m = found.single;
        plain(s.substring(0, m.start), mono);
        link(s.substring(m.start, m.end), m.link, mono);
        plain(s.substring(m.end), mono);
        return;
      }
      plain(s, mono.copyWith(backgroundColor: c.surfaceRaised));
    }

    for (final seg in parseTabRefs(widget.text, tabs)) {
      switch (seg) {
        case RefText(:final v):
          words(v, base);
        case RefBold(:final v):
          words(v, base.copyWith(fontWeight: FontWeight.w700, color: c.text));
        case RefCode(:final v):
          code(v);
        case RefOk(:final v):
          plain(v, base.copyWith(color: c.success, fontWeight: FontWeight.w600));
        case RefBad(:final v):
          plain(v, base.copyWith(color: c.danger, fontWeight: FontWeight.w600));
        case RefTabSeg(:final tab):
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: TabChip(tab: tab, fontSize: (base.fontSize ?? 14) - 1),
            ),
          );
          offset += 1; // a WidgetSpan is one character of the text
      }
    }
    _keep(used);
    _ranges = ranges;
    final text = Text.rich(
      TextSpan(children: spans),
      key: _text,
      style: base,
    );
    if (_ranges.isEmpty) return text;
    return LinkGestures(
      hit: (global) => linkAt(_text.currentContext, global, _ranges),
      onPress: (l) {
        if (l != _pressed) setState(() => _pressed = l);
      },
      onLongPress: (hit) =>
          unawaited(longPressLink(context, hit.link, cwd: widget.cwd, agentId: widget.agentId, anchor: hit.rect)),
      child: text,
    );
  }
}

/// A tab named in the sysop's words: its sprite and name on a soft pill. A tap opens its Lens (a closed tab's says so,
/// and can wake it when the box parked it); dimmed when the box no longer has it; a tab this app never saw is only words.
class TabChip extends StatelessWidget {
  const TabChip({super.key, required this.tab, this.fontSize = 13});

  final RefTab tab;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final chip = Container(
      padding: const EdgeInsets.fromLTRB(3, 1, 7, 1),
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SbSprite(tab.sprite, size: 16),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              tab.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.sans(
                fontSize: fontSize,
                height: 18 / fontSize,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
          ),
        ],
      ),
    );
    final label = tab.live
        ? l10n.tabRefOpen(tab.name)
        : (tab.unknown ? l10n.tabRefGone(tab.name) : l10n.tabRefClosed(tab.name));
    void open() => unawaited(context.push(Routes.lens(tab.address)));
    return Semantics(
      button: !tab.unknown,
      label: label,
      onTap: tab.unknown ? null : open,
      excludeSemantics: true,
      child: Opacity(
        opacity: tab.live ? 1 : 0.5,
        child: tab.unknown
            ? chip
            : GestureDetector(
                key: Key('tab-ref-${tab.address}'),
                behavior: HitTestBehavior.opaque,
                onTap: open,
                child: chip,
              ),
      ),
    );
  }
}
