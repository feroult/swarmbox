import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_terminal/swarmbox_terminal.dart';

import '../../../core/l10n/l10n.dart';
import '../application/live_terminal.dart';
import '../application/terminal_prefs.dart';
import '../domain/terminal_links.dart';
import 'terminal_link_hits.dart';

/// The tab's terminal as the box streams it (m-v1 1.13): its history to scroll back through with momentum, "Jump to
/// live" while scrolled back, a tap on a link opens it (any other tap: [onTap], type here), a long press selects with
/// the platform's copy menu (Copy, Paste, Copy screen).
class LiveTerminalView extends ConsumerWidget {
  const LiveTerminalView({
    super.key,
    required this.agentId,
    required this.fontSize,
    required this.background,
    required this.padding,
    required this.onTap,
    required this.onLink,
    required this.onCopyScreen,
    this.onPaste,
  });

  final String agentId;
  final double fontSize;
  final Color background;
  final EdgeInsets padding;
  final VoidCallback onTap;
  final ValueChanged<LinkHit> onLink;
  final VoidCallback? onPaste;
  final void Function(List<String> lines, int cols) onCopyScreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final buffer = ref.watch(liveTerminalProvider(agentId).notifier).buffer;
    final l10n = context.l10n;
    return SbTerminalSurface(
      key: const Key('terminal-live'),
      buffer: buffer,
      fontSize: fontSize,
      lineHeight: terminalLineHeightRatio,
      background: background,
      padding: padding,
      jumpLabel: l10n.terminalLiveJump,
      onJump: HapticFeedback.selectionClick,
      onCopied: HapticFeedback.lightImpact,
      onPaste: onPaste,
      copyScreenLabel: l10n.terminalCopyScreen,
      onCopyScreen: (lines) => onCopyScreen(lines, buffer.cols),
      onTap: (col, line, _, global) {
        final link = liveLinkAt(buffer, col, line);
        if (link == null) {
          onTap();
        } else {
          onLink((link: link, rect: Rect.fromCenter(center: global, width: 24, height: 24)));
        }
      },
    );
  }
}

/// The link (a URL, a path) at column [col] of line [line] of [buffer], read with its neighbours so a URL wrapped onto
/// the next row is whole.
TerminalLink? liveLinkAt(TerminalBuffer buffer, int col, int line) {
  final rows = [buffer.lineText(line - 1), buffer.lineText(line), buffer.lineText(line + 1)];
  for (final l in findRowLinks(rows, width: buffer.cols)) {
    if (l.row == 1 && col >= l.start && col < l.end) return l.link;
  }
  return null;
}
