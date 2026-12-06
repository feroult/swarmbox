import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../router/routes.dart';
import '../../common/presentation/two_pane.dart';
import '../../connection/domain/connection_info.dart';
import '../domain/sysop_home.dart';
import 'inbox_sheet.dart';
import 'new_session_sheet.dart';

/// Home's header: the SwarmBox cube, the box's name and a status line that gives way instead of being cut (a tap opens
/// the Box hub, where Connection, Previews, Usage, Files and Settings are), the quiet Inbox pill and `+` New session.
class SysopHead extends StatelessWidget {
  const SysopHead({super.key, required this.home, this.shellCount = 0, this.alsoWaiting = 0, this.onDemo});

  final SysopHome home;
  final int shellCount;

  /// What else waits in the Inbox beside the sysop's own: the stacks waiting for trust (M56).
  final int alsoWaiting;

  /// The demo's way to Connect, once home's list has scrolled on a phone held upright (the capsule at the list's foot
  /// gives way to it): the Demo chip becomes this button, beside the Inbox. Null: the chip is only a mark.
  final VoidCallback? onDemo;

  (String, Color)? _linkWord(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return switch (home.link) {
      ConnectionHealth.live || ConnectionHealth.connecting => null,
      ConnectionHealth.reconnecting => (
        home.lastLive == null ? l10n.linkReconnecting : l10n.linkOfflineSince(home.lastLive!.toLocal()),
        c.warning,
      ),
      ConnectionHealth.needsLogin => (l10n.linkNeedsLogin, c.danger),
      ConnectionHealth.incompatible => (l10n.linkIncompatible, c.danger),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final count = home.needsYouCount + alsoWaiting;
    final linkWord = _linkWord(context);
    // In two panes, the box's hub (or a screen it opened) is on the right.
    final hubOpen = [
      Routes.box,
      Routes.settings,
      Routes.connection,
      Routes.previews,
      Routes.usage,
    ].any((path) => paneShows(context, path));
    final demoButton = onDemo != null && home.mark == SourceMark.demo;
    final mark = switch (home.mark) {
      _ when demoButton => null,
      SourceMark.none => null,
      SourceMark.demo => l10n.demoBadge,
      SourceMark.readOnly => l10n.readOnlyBadge,
    };
    // The status, in the order it gives way when the line is narrow: shells first, then busy; the agents stay.
    final agents = l10n.homeSubAgents(home.agents.length);
    final busy = l10n.homeSubBusy(home.busy);
    final shells = shellCount > 0 ? l10n.homeSubShells(shellCount) : null;
    final spoken = [home.boxName, ?linkWord?.$1, agents, busy, ?shells, ?mark].join(', ');

    // A phone on its side: the head is one 48 px row (the cube smaller, no room around it), so the list keeps most of
    // the short screen (mobile plan §2 flaw 4).
    final compact = context.isPhoneLandscape;
    // Its own layer on the screen's colour (and its golden is the head alone).
    return RepaintBoundary(
      child: ColoredBox(
        color: c.background,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: compact ? 48 : 56),
          child: Padding(
            // The buttons' 48 px tap targets take the padding they once had: the head and its icons stay where they were.
            padding: compact ? const EdgeInsets.fromLTRB(8, 0, 10, 0) : const EdgeInsets.fromLTRB(8, 2, 10, 2),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    container: true,
                    button: true,
                    label: spoken,
                    hint: l10n.homeHeadHint,
                    selected: isTwoPane(context) ? hubOpen : null, // a selected state only beside the detail
                    child: InkWell(
                      key: const Key('head-link'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => openDetail(context, Routes.box),
                      child: ExcludeSemantics(
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: compact ? 2 : 4),
                          decoration: hubOpen
                              ? BoxDecoration(
                                  color: c.accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                )
                              : null,
                          child: Row(
                            children: [
                              SbCubeMark(size: compact ? 24 : 28),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            home.boxName,
                                            key: const Key('head-title'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: SbTheme.sans(
                                              fontSize: 17,
                                              height: 21 / 17,
                                              fontWeight: FontWeight.w700,
                                              color: c.text,
                                            ).copyWith(letterSpacing: -0.3),
                                          ),
                                        ),
                                        if (mark != null) ...[const SizedBox(width: 8), _MarkChip(mark)],
                                      ],
                                    ),
                                    if (!compact) const SizedBox(height: 2),
                                    _StatusLine(
                                      dot: linkWord != null ? linkWord.$2 : c.success,
                                      linkWord: linkWord,
                                      counts: [
                                        [agents, busy, ?shells],
                                        [agents, busy],
                                        [agents],
                                        // Offline on a narrow phone: the link's word alone (M59).
                                        if (linkWord != null) const [],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SizeTransition(sizeFactor: animation, axis: Axis.horizontal, child: child),
                  ),
                  child: demoButton
                      ? Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _DemoButton(onTap: onDemo!),
                        )
                      : const SizedBox.shrink(),
                ),
                // Quiet Inbox pill: muted when clear, amber with count when items need you. Its tap target is 48 × 48, the
                // pill inside it as drawn.
                Semantics(
                  identifier: 'home.inbox',
                  button: true,
                  label: count > 0 ? '${l10n.inboxTitle}, $count' : l10n.inboxTitle,
                  child: InkWell(
                    key: const Key('to-inbox'),
                    customBorder: const StadiumBorder(),
                    onTap: () => showInboxSheet(context),
                    child: ExcludeSemantics(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        child: Center(
                          widthFactor: 1,
                          heightFactor: 1,
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 11),
                            decoration: BoxDecoration(
                              color: count > 0 ? c.warning.withValues(alpha: 0.14) : c.surfaceRaised,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: count > 0 ? c.warning.withValues(alpha: 0.36) : c.separator),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (count > 0) ...[
                                  const SbStateDot(SbDot.blocked),
                                  const SizedBox(width: 5),
                                  Text(
                                    '$count',
                                    key: const Key('needs-you'),
                                    style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w700, color: c.warning),
                                  ),
                                ] else
                                  Text(
                                    l10n.inboxTitle,
                                    style: SbTheme.sans(fontSize: 12, fontWeight: FontWeight.w500, color: c.textDim),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Semantics(
                  container: true,
                  identifier: 'home.new-session',
                  child: IconButton(
                    key: const Key('to-new-session'),
                    tooltip: l10n.newSessionTitle,
                    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      backgroundColor: c.accentBg,
                      foregroundColor: c.accent,
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    onPressed: () => showNewSessionSheet(context),
                    icon: SbIcon('plus', size: 17, color: c.accent),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The head's status line: the link's dot, its word when it is not live, the counts. Of [counts] (longest first) it
/// shows the first that fits on one line, and never wraps: the last is cut when even it does not fit (a very large
/// text).
class _StatusLine extends StatefulWidget {
  const _StatusLine({required this.dot, required this.linkWord, required this.counts});

  final Color dot;
  final (String, Color)? linkWord;
  final List<List<String>> counts;

  @override
  State<_StatusLine> createState() => _StatusLineState();
}

class _StatusLineState extends State<_StatusLine> {
  // A font that arrives after the first frame (the web loads them) changes every width: measure again.
  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    super.dispose();
  }

  void _fontsChanged() {
    if (mounted) setState(() {});
  }

  TextSpan _span(BuildContext context, List<String> parts) {
    final c = SbColors.of(context);
    final word = widget.linkWord;
    return TextSpan(
      style: SbTheme.sans(fontSize: 11.5, height: 15 / 11.5, color: c.textDim),
      children: [
        if (word != null) ...[
          TextSpan(
            text: word.$1,
            style: TextStyle(color: word.$2, fontWeight: FontWeight.w500),
          ),
          if (parts.isNotEmpty) const TextSpan(text: ' · '),
        ],
        TextSpan(text: parts.join(' · ')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final inherited = DefaultTextStyle.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: scaler.scale(4.5)),
          // A still dot, whatever the link does: the banner under the head says what it is trying (M59).
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: widget.dot, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              var chosen = _span(context, widget.counts.last);
              for (final parts in widget.counts) {
                final span = _span(context, parts);
                // Measured as Text.rich lays it out: on the inherited style, in the app's language.
                final painter = TextPainter(
                  text: TextSpan(style: inherited.style, children: [span]),
                  textDirection: direction,
                  textScaler: scaler,
                  locale: Localizations.maybeLocaleOf(context),
                  textHeightBehavior: inherited.textHeightBehavior,
                  textWidthBasis: inherited.textWidthBasis,
                  maxLines: 1,
                )..layout(maxWidth: constraints.maxWidth);
                final fits = !painter.didExceedMaxLines;
                painter.dispose();
                if (fits) {
                  chosen = span;
                  break;
                }
              }
              return Text.rich(chosen, key: const Key('head-sub'), maxLines: 1, overflow: TextOverflow.ellipsis);
            },
          ),
        ),
      ],
    );
  }
}

/// The demo's mark as a button (the list scrolled, the capsule gone from its foot): "Demo ›" in the head, 48 high, that
/// pushes Connect as the capsule did.
class _DemoButton extends StatelessWidget {
  const _DemoButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Semantics(
      container: true,
      button: true,
      label: l10n.onboardingDemoCapsule,
      hint: l10n.onboardingDemoCapsuleHint,
      child: InkWell(
        key: const Key('head-demo'),
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Container(
                height: 32,
                padding: const EdgeInsets.only(left: 10, right: 4),
                decoration: ShapeDecoration(
                  color: c.accentBg,
                  shape: StadiumBorder(side: BorderSide(color: c.accent.withValues(alpha: 0.45))),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.science_rounded, size: 14, color: c.accent),
                    const SizedBox(width: 5),
                    Text(
                      l10n.demoBadge,
                      maxLines: 1,
                      style: SbTheme.mono(fontSize: 11, height: 14 / 11, fontWeight: FontWeight.w700, color: c.accent),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 16, color: c.accent),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The demo or read-only mark: a small chip beside the box's name, never a word on the status line.
class _MarkChip extends StatelessWidget {
  const _MarkChip(this.mark);

  final String mark;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      key: const Key('head-mark'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        mark,
        maxLines: 1,
        style: SbTheme.mono(fontSize: 10, height: 14 / 10, fontWeight: FontWeight.w700, color: c.accent),
      ),
    );
  }
}
