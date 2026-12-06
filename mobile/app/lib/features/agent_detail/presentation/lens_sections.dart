import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../agents/domain/agent_card.dart';
import '../../common/presentation/link_sheet.dart';
import '../../common/presentation/linked_text.dart';
import '../../common/presentation/step_up_sheet.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/lens_provider.dart';
import '../application/screen_poller.dart';
import '../application/summary_ask.dart';
import '../application/summary_log.dart';
import '../domain/lens.dart';
import '../domain/terminal_links.dart';
import 'terminal_link_hits.dart';

/// `.section-h`: a label in mono 10.5 · +0.1em, with something on its right.
class LensSectionHead extends StatelessWidget {
  const LensSectionHead({super.key, required this.label, this.trailing});

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    // The trailing part takes at most two thirds of the row, so large text wraps instead of overflowing.
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: SbTheme.mono(fontSize: 10.5, height: 16 / 10.5, color: c.textDim).copyWith(letterSpacing: 1.05),
            ),
          ),
          if (trailing != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 2 / 3),
              child: trailing,
            ),
        ],
      ),
    );
  }
}

/// The tab's day, as the sysop tells it (the gold prototype's `.ad-feed`): its summaries seen since the app started and
/// what it did in the tab, oldest first; each with the sysop's sprite, the words, and a badge of why with its time. The
/// newest summary is bright (in the colour of what it asks; dimmed with "the tab has moved on since" when stale), the
/// rest soft. Refresh asks for a summary now.
class LensTimeline extends ConsumerStatefulWidget {
  const LensTimeline({super.key, required this.lens});

  final Lens lens;

  @override
  ConsumerState<LensTimeline> createState() => _LensTimelineState();
}

class _LensTimelineState extends ConsumerState<LensTimeline> {
  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    // A summary is asked for by pulling the Lens down (§0.5: pull to refresh, not a Refresh button); what came of it
    // is said under the summary.
    final ask = ref.watch(summaryAskProvider(widget.lens.card.agentId));
    final line = switch (ask) {
      null => null,
      SummaryAsk(failure: final f?) => context.failureWords(f),
      _ => l10n.summaryAsked,
    };
    final alarm = ask?.failure != null;
    final summaries = ref.watch(tabSummariesProvider(widget.lens.card.agentId));
    final unable = ref.watch(unableProvider);
    final canAsk = ref.watch(canSummarizeProvider) && unable == null;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String hm(DateTime t) => DateFormat.Hm(locale).format(t.toLocal());

    final current = summaries.lastOrNull;
    final rawEntries = <(DateTime, _TimelineData)>[
      for (final s in summaries)
        (
          s.at,
          identical(s, current)
              ? _TimelineData(
                  key: const Key('lens-summary-current'),
                  textKey: const Key('lens-summary-text'),
                  text: s.text,
                  color: switch (s.attention) {
                    Attention.waiting => c.warning,
                    Attention.failed => c.danger,
                    Attention.review || Attention.none => c.text,
                  },
                  dimmed: s.stale,
                  pill: l10n.timelinePill(s.cause.name),
                  pillIcon: _causeIcon(s.cause),
                  time: hm(s.at),
                  note: s.stale ? l10n.summaryStale : null,
                  noteKey: const Key('lens-summary-stale'),
                  isSummary: true,
                  linked: true,
                )
              : _TimelineData(
                  text: s.text,
                  color: c.textMuted,
                  pill: l10n.timelinePill(s.cause.name),
                  pillIcon: _causeIcon(s.cause),
                  time: hm(s.at),
                  isSummary: true,
                  linked: true,
                ),
        ),
      for (final step in widget.lens.steps)
        (
          step.at,
          _TimelineData(
            text: step.label,
            color: c.textMuted,
            pill: l10n.timelineStepPill(step.failed ? 'failed' : (step.done ? 'done' : 'running')),
            pillIcon: step.failed
                ? Icons.error_outline_rounded
                : (step.done ? Icons.check_rounded : Icons.autorenew_rounded),
            pillColor: step.failed ? c.danger : (step.done ? null : c.attention),
            time: hm(step.at),
            isSummary: false,
          ),
        ),
      // No summary yet: said now, after what the sysop did. Stuck, it says where to look instead (M83).
      if (current == null)
        (
          ref.watch(timelineNowProvider),
          _TimelineData(
            text: widget.lens.card.axis == AgentAxis.stuck ? l10n.summaryNoneStuck : l10n.summaryNone,
            color: c.textMuted,
            isSummary: true,
          ),
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    // .day-div before each day's entries: Today, Yesterday, or the date (the phone's days).
    final now = ref.watch(timelineNowProvider).toLocal();
    DateTime day(DateTime t) => DateUtils.dateOnly(t.toLocal());
    String dayLabel(DateTime d) {
      final diff = DateUtils.dateOnly(now).difference(d).inDays;
      if (diff <= 0) return l10n.todayLabel;
      if (diff == 1) return l10n.yesterdayLabel;
      return DateFormat.MMMd(locale).format(d).toUpperCase();
    }

    Widget divider(String label) => Row(
      children: [
        Expanded(child: Divider(height: 1, color: c.separator)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label, // .day-div: mono 10, +0.08em, dim
            style: SbTheme.mono(fontSize: 10, color: c.textDim).copyWith(letterSpacing: 0.8),
          ),
        ),
        Expanded(child: Divider(height: 1, color: c.separator)),
      ],
    );
    final children = <Widget>[];
    DateTime? lastDay;
    for (var i = 0; i < rawEntries.length; i++) {
      final e = rawEntries[i];
      final d = day(e.$1);
      final isFirstInDay = lastDay == null || d != lastDay;
      final isLastInDay = i == rawEntries.length - 1 || day(rawEntries[i + 1].$1) != d;
      if (isFirstInDay) {
        if (children.isNotEmpty) children.add(const SizedBox(height: 16));
        children
          ..add(divider(dayLabel(d)))
          ..add(const SizedBox(height: 12));
        lastDay = d;
      }
      children.add(
        _TimelineEntry(
          key: e.$2.key,
          textKey: e.$2.textKey,
          text: e.$2.text,
          color: e.$2.color,
          pill: e.$2.pill,
          pillIcon: e.$2.pillIcon,
          pillColor: e.$2.pillColor,
          time: e.$2.time,
          note: e.$2.note,
          noteKey: e.$2.noteKey,
          dimmed: e.$2.dimmed,
          showSprite: e.$2.isSummary || isFirstInDay,
          linkedFor: e.$2.linked ? widget.lens : null,
          connectBelow: !isLastInDay,
        ),
      );
    }

    final column = Column(
      key: const Key('lens-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...children,
        if (line != null)
          Padding(
            padding: const EdgeInsets.only(left: 28, top: 8),
            child: Text(
              line,
              key: const Key('lens-summary-asked'),
              style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: alarm ? c.danger : c.textDim),
            ),
          ),
      ],
    );
    if (!canAsk) return column;
    // A screen reader cannot pull: the same ask is an action on the summary.
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.summaryRefresh): () =>
            unawaited(ref.read(summaryAskProvider(widget.lens.card.agentId).notifier).ask()),
      },
      child: column,
    );
  }
}

/// Why the sysop wrote a summary, as an icon beside its word.
IconData _causeIcon(SummaryCause cause) => switch (cause) {
  SummaryCause.turn => Icons.keyboard_return_rounded,
  SummaryCause.done => Icons.check_circle_outline_rounded,
  SummaryCause.blocked => Icons.back_hand_outlined,
  SummaryCause.cwd => Icons.folder_outlined,
  SummaryCause.asked => Icons.person_outline_rounded,
  SummaryCause.catchup => Icons.history_rounded,
  SummaryCause.other => Icons.update_rounded,
};

final class _TimelineData {
  const _TimelineData({
    this.key,
    this.textKey,
    required this.text,
    required this.color,
    this.pill,
    this.pillIcon,
    this.pillColor,
    this.time,
    this.note,
    this.noteKey,
    this.dimmed = false,
    required this.isSummary,
    this.linked = false,
  });

  final Key? key;
  final Key? textKey;
  final String text;
  final Color color;
  final String? pill;
  final IconData? pillIcon;
  final Color? pillColor;
  final String? time;
  final String? note;
  final Key? noteKey;
  final bool dimmed;
  final bool isSummary;

  /// The sysop's words of the tab (a summary): what they name is usable. Not its steps, which name the tab itself.
  final bool linked;
}

/// One entry of the timeline (`.sum-entry`): a connected vertical rail on the left (sysop sprite on summary entries,
/// subtle node on intermediate steps), the words (sans 14 · 1.5), and under them why in a quiet word with its icon (not
/// a boxed badge), the time, and a note.
class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    super.key,
    required this.text,
    required this.color,
    this.textKey,
    this.pill,
    this.pillIcon,
    this.pillColor,
    this.time,
    this.note,
    this.noteKey,
    this.dimmed = false,
    this.showSprite = true,
    this.connectBelow = false,
    this.linkedFor,
  });

  final String text;
  final Color color;
  final Key? textKey;
  final String? pill;
  final IconData? pillIcon;
  final Color? pillColor;
  final String? time;
  final String? note;
  final Key? noteKey;
  final bool dimmed;
  final bool showSprite;
  final bool connectBelow;

  /// The tab whose words these are, when they are linked ([LinkedText]): its folder resolves relative paths, and it
  /// is not a chip of itself.
  final Lens? linkedFor;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final meta = SbTheme.mono(fontSize: 10.5, height: 15 / 10.5, color: c.textDim);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 16,
            child: Column(
              children: [
                if (showSprite)
                  const Padding(padding: EdgeInsets.only(top: 3), child: SbSprite('sysop', size: 16))
                else
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: pillColor ?? c.textDim.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                if (connectBelow)
                  Expanded(
                    child: Container(width: 1.5, margin: const EdgeInsets.only(top: 4), color: c.separator),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: connectBelow ? 14 : 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Opacity(
                    opacity: dimmed ? 0.55 : 1,
                    child: linkedFor == null
                        ? Text(
                            text,
                            key: textKey,
                            style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: color),
                          )
                        : LinkedText(
                            text,
                            key: textKey,
                            style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: color),
                            cwd: linkedFor!.cwd,
                            agentId: linkedFor!.card.agentId,
                            self: linkedFor!.card.agentId,
                          ),
                  ),
                  if (pill != null || time != null || note != null) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (pill != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (pillIcon != null) ...[
                                Icon(pillIcon, size: 13, color: pillColor ?? c.textDim),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                pill!,
                                style: SbTheme.sans(fontSize: 12, height: 16 / 12, color: c.textMuted),
                              ),
                            ],
                          ),
                        if (time != null) Text(time!, style: meta),
                        if (time != null && note != null) Text('·', style: meta),
                        if (note != null) Text(note!, key: noteKey, style: meta),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The tab's screen, redacted, in mono on the terminal's well (sysop-first-design §3.9): read every 2 s while the Lens
/// is the screen in front and the app is in the foreground, never otherwise; the newest lines at the bottom.
class LensScreenText extends ConsumerStatefulWidget {
  const LensScreenText({
    super.key,
    required this.agentId,
    this.height = 280,
    this.showHeader = true,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.onTap,
  });

  final String agentId;

  /// Its well's height: the Lens gives it most of the room.
  final double height;

  /// Whether to render the `SCREEN / redacted` header above the terminal well.
  final bool showHeader;

  /// Corner radius of the terminal well; pass [BorderRadius.zero] when clipped by a parent card.
  final BorderRadius borderRadius;

  /// Given, the well is a preview: a tap that misses its links calls it, a drag scrolls what holds it, and its text is
  /// not selected. Null: the text can be selected and scrolled. A tap on a link opens its sheet either way.
  final VoidCallback? onTap;

  @override
  ConsumerState<LensScreenText> createState() => _LensScreenTextState();
}

class _LensScreenTextState extends ConsumerState<LensScreenText> {
  late final AppLifecycleListener _lifecycle;
  late final ScreenPoller _poller;
  bool _front = true;

  /// Wraps the screen's text: where a tap lands in it.
  final _text = GlobalKey();

  /// The link a finger is down on: drawn pressed.
  TerminalLink? _pressed;

  bool get _foreground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  @override
  void initState() {
    super.initState();
    _poller = ref.read(screenProvider(widget.agentId).notifier);
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _update());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _front = ModalRoute.of(context)?.isCurrent ?? true;
    _update();
  }

  void _update() => _poller.watch(this, on: _front && _foreground);

  @override
  void dispose() {
    _lifecycle.dispose();
    _poller.watch(this, on: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final screen = ref.watch(screenProvider(widget.agentId));
    final note = !screen.loaded
        ? (screen.failed ? l10n.screenFailed : l10n.screenLoading)
        : (screen.lines.every((l) => l.trim().isEmpty) ? l10n.screenEmpty : null);
    return Column(
      key: const Key('lens-screen'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader) ...[
          LensSectionHead(
            label: l10n.screenHeader,
            trailing: Text(
              screen.failed && screen.loaded ? l10n.screenFailed : l10n.screenRedacted,
              style: SbTheme.mono(fontSize: 10.5, height: 16 / 10.5, color: screen.failed ? c.danger : c.textDim),
            ),
          ),
          const SizedBox(height: 8),
        ],
        // The terminal follows the flavour, as the full-screen terminal does.
        Container(
          key: const Key('lens-screen-well'),
          // As tall as what it shows, up to the room the Lens gives it: a short screen is not a tall empty well.
          constraints: BoxConstraints(minHeight: 96, maxHeight: widget.height),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          // Opaque: the well is a shade over the theme's background, whatever lies under it.
          decoration: BoxDecoration(color: Color.alphaBlend(c.sunken, c.background), borderRadius: widget.borderRadius),
          child: note != null
              ? Align(
                  alignment: Alignment.bottomLeft,
                  heightFactor: 1,
                  child: Text(
                    note,
                    style: SbTheme.mono(fontSize: 12, height: 17 / 12, color: c.textDim),
                  ),
                )
              : _screenText(tidyScreen(screen.lines), c),
        ),
      ],
    );
  }

  /// The screen's rows (mono 12/17, their padding trimmed), the newest at the bottom as in a terminal, with their
  /// links underlined: a tap on one opens its sheet.
  Widget _screenText(List<String> rows, SbColors c) {
    final preview = widget.onTap != null;
    final links = findRowLinks(rows);
    final ranges = linkRanges(rows, links);
    final blue = SbTermPalette.of(context).index(4); // the flavour's link colour, as the full-screen terminal's
    final link = linkStyle(blue);
    final down = linkStyle(blue, pressed: true);
    final spans = <InlineSpan>[];
    for (final (i, row) in rows.indexed) {
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      var at = 0;
      for (final l in links.where((l) => l.row == i)) {
        if (l.start > at) spans.add(TextSpan(text: row.substring(at, l.start)));
        spans.add(TextSpan(text: row.substring(l.start, l.end), style: l.link == _pressed ? down : link));
        at = l.end;
      }
      if (at < row.length) spans.add(TextSpan(text: row.substring(at)));
    }
    final lens = context;
    final cwd = ref.read(lensProvider(widget.agentId))?.cwd;
    LinkHit? hitAt(Offset at) => linkAt(_text.currentContext, at, ranges);
    Widget text = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final hit = hitAt(d.globalPosition);
        if (hit != null) {
          unawaited(tapLink(lens, hit.link, cwd: cwd, agentId: widget.agentId, anchor: hit.rect));
        } else {
          widget.onTap?.call();
        }
      },
      child: KeyedSubtree(
        key: _text,
        child: Text.rich(
          TextSpan(children: spans),
          key: const Key('lens-screen-text'),
          style: SbTheme.mono(fontSize: 12, height: 17 / 12, color: c.textMuted),
        ),
      ),
    );
    text = LinkGestures(
      hit: hitAt,
      onLongPress: (hit) =>
          unawaited(longPressLink(lens, hit.link, cwd: cwd, agentId: widget.agentId, anchor: hit.rect)),
      onPress: (l) {
        if (l != _pressed && mounted) setState(() => _pressed = l);
      },
      child: text,
    );
    if (!preview) text = SelectionArea(child: text);
    return SingleChildScrollView(
      reverse: true,
      physics: preview ? const NeverScrollableScrollPhysics() : null,
      child: SizedBox(width: double.infinity, child: text),
    );
  }
}

/// One key of the terminal accessory bar: its widget-key slug, the box's key name (`swarmbox-tabs` KEYS) or literal
/// character, and whether holding it repeats (the arrows and page keys).
typedef TerminalKeySpec = ({String name, String keys, bool repeatable});

/// The terminal's keys, split into swipeable pages of the keyboard accessory bar:
/// 0. Esc, Tab, ^C, the four arrows and Enter (today's row);
/// 1. Control chords (^D ^Z ^L ^R ^A ^E);
/// 2. Navigation (⇧Tab, Home, End, PgUp, PgDn);
/// 3. Shell symbols (`| ~ / - _ \``).
const terminalKeyPages = <List<TerminalKeySpec>>[
  [
    (name: 'esc', keys: '{Esc}', repeatable: false),
    (name: 'tab', keys: '{Tab}', repeatable: false),
    (name: 'ctrl-c', keys: '{C-c}', repeatable: false),
    (name: 'left', keys: '{Left}', repeatable: true),
    (name: 'up', keys: '{Up}', repeatable: true),
    (name: 'down', keys: '{Down}', repeatable: true),
    (name: 'right', keys: '{Right}', repeatable: true),
    (name: 'enter', keys: '{Enter}', repeatable: false),
  ],
  [
    (name: 'ctrl-d', keys: '{C-d}', repeatable: false),
    (name: 'ctrl-z', keys: '{C-z}', repeatable: false),
    (name: 'ctrl-l', keys: '{C-l}', repeatable: false),
    (name: 'ctrl-r', keys: '{C-r}', repeatable: false),
    (name: 'ctrl-a', keys: '{C-a}', repeatable: false),
    (name: 'ctrl-e', keys: '{C-e}', repeatable: false),
  ],
  [
    (name: 'shift-tab', keys: '{BTab}', repeatable: false),
    (name: 'home', keys: '{Home}', repeatable: false),
    (name: 'end', keys: '{End}', repeatable: false),
    (name: 'pgup', keys: '{PgUp}', repeatable: true),
    (name: 'pgdn', keys: '{PgDn}', repeatable: true),
  ],
  [
    (name: 'pipe', keys: '|', repeatable: false),
    (name: 'tilde', keys: '~', repeatable: false),
    (name: 'slash', keys: '/', repeatable: false),
    (name: 'hyphen', keys: '-', repeatable: false),
    (name: 'underscore', keys: '_', repeatable: false),
    (name: 'backtick', keys: '`', repeatable: false),
  ],
];

/// The first page's keys as `(name, keys)` pairs, kept for callers and tests.
const terminalKeys = <(String, String)>[
  ('esc', '{Esc}'),
  ('tab', '{Tab}'),
  ('ctrl-c', '{C-c}'),
  ('left', '{Left}'),
  ('up', '{Up}'),
  ('down', '{Down}'),
  ('right', '{Right}'),
  ('enter', '{Enter}'),
];

/// The terminal's paged keyboard accessory bar: scrolls horizontally across [terminalKeyPages], repeats held arrow and
/// page keys with a light haptic on every press, and optionally pins a Paste key on the right (and a [leading] control
/// in full-screen landscape).
class LensKeyGrid extends StatefulWidget {
  const LensKeyGrid({
    super.key,
    required this.keyPrefix,
    required this.onKey,
    this.onPaste,
    this.leading,
    this.paged = false,
  });

  /// The keys' own keys' prefix (`key-`, `shell-key-`), for tests.
  final String keyPrefix;

  /// What a key sends; null: the keys are disabled.
  final ValueChanged<String>? onKey;

  /// When given, pins a Paste key at the right end of the bar.
  final VoidCallback? onPaste;

  /// Optional compact leading widget (e.g. a back button when the head is hidden in landscape).
  final Widget? leading;

  /// When true (the terminal's keyboard accessory bar), renders all [terminalKeyPages] in a horizontal pager with page
  /// dots. When false (inline inside a Lens dialog), renders only the primary row with no nested scrollable.
  final bool paged;

  @override
  State<LensKeyGrid> createState() => _LensKeyGridState();
}

class _LensKeyGridState extends State<LensKeyGrid> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _fire(String keys) {
    final cb = widget.onKey;
    if (cb == null) return;
    unawaited(HapticFeedback.lightImpact());
    cb(keys);
  }

  void _jumpTo(int index) {
    if (index == _page) return;
    unawaited(HapticFeedback.selectionClick());
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
    } else {
      unawaited(_pages.animateToPage(index, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final total = terminalKeyPages.length;
    Widget buildPageRow(int pageIndex) {
      final specs = terminalKeyPages[pageIndex];
      return Row(
        key: Key('${widget.keyPrefix}page-row-$pageIndex'),
        children: [
          for (final (i, spec) in specs.indexed) ...[
            if (i > 0) SizedBox(width: pageIndex == 0 && i == 3 ? 8 : 4),
            Expanded(
              child: _KeyButton(
                key: Key('${widget.keyPrefix}${spec.name}'),
                label: _keyLabel(l10n, spec.name),
                semantics: _keySemantics(l10n, spec.name),
                repeatable: spec.repeatable,
                onPressed: widget.onKey == null ? null : () => _fire(spec.keys),
              ),
            ),
          ],
        ],
      );
    }

    if (!widget.paged) {
      return SizedBox(key: Key('${widget.keyPrefix}grid'), height: 40, child: buildPageRow(0));
    }
    return Column(
      key: Key('${widget.keyPrefix}grid'),
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 40,
          child: Row(
            children: [
              if (widget.leading != null) ...[widget.leading!, const SizedBox(width: 6)],
              Expanded(
                child: PageView.builder(
                  key: Key('${widget.keyPrefix}pager'),
                  controller: _pages,
                  itemCount: total,
                  onPageChanged: (i) {
                    if (i != _page) {
                      unawaited(HapticFeedback.selectionClick());
                      setState(() => _page = i);
                    }
                  },
                  itemBuilder: (context, pageIndex) => buildPageRow(pageIndex),
                ),
              ),
              if (widget.onPaste != null) ...[
                const SizedBox(width: 6),
                SizedBox(
                  width: 52,
                  child: _KeyButton(
                    key: Key('${widget.keyPrefix}paste'),
                    label: l10n.terminalPaste,
                    semantics: l10n.terminalPaste,
                    accent: true,
                    onPressed: widget.onKey == null
                        ? null
                        : () {
                            unawaited(HapticFeedback.lightImpact());
                            widget.onPaste!();
                          },
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < total; i++)
              Semantics(
                button: true,
                selected: i == _page,
                label: l10n.terminalKeyPage(i + 1, total),
                child: GestureDetector(
                  key: Key('${widget.keyPrefix}page-$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _jumpTo(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      width: i == _page ? 14 : 5,
                      height: 4,
                      decoration: BoxDecoration(
                        color: i == _page ? c.accentBright : c.textDim.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  static String _keyLabel(AppLocalizations l10n, String name) => switch (name) {
    'esc' => l10n.keyEsc,
    'tab' => l10n.keyTab,
    'ctrl-c' => '^C',
    'left' => '←',
    'up' => '↑',
    'down' => '↓',
    'right' => '→',
    'enter' => '↵',
    'ctrl-d' => '^D',
    'ctrl-z' => '^Z',
    'ctrl-l' => '^L',
    'ctrl-r' => '^R',
    'ctrl-a' => '^A',
    'ctrl-e' => '^E',
    'shift-tab' => '⇧Tab',
    'home' => l10n.terminalKeyHome,
    'end' => l10n.terminalKeyEnd,
    'pgup' => 'PgUp',
    'pgdn' => 'PgDn',
    'pipe' => '|',
    'tilde' => '~',
    'slash' => '/',
    'hyphen' => '-',
    'underscore' => '_',
    'backtick' => '`',
    _ => name,
  };

  static String? _keySemantics(AppLocalizations l10n, String name) => switch (name) {
    'ctrl-c' => l10n.keyCtrlC,
    'left' => l10n.keyLeft,
    'up' => l10n.keyUp,
    'down' => l10n.keyDown,
    'right' => l10n.keyRight,
    'enter' => l10n.keyEnter,
    'ctrl-d' => l10n.terminalKeyCtrlD,
    'ctrl-z' => l10n.terminalKeyCtrlZ,
    'ctrl-l' => l10n.terminalKeyCtrlL,
    'ctrl-r' => l10n.terminalKeyCtrlR,
    'ctrl-a' => l10n.terminalKeyCtrlA,
    'ctrl-e' => l10n.terminalKeyCtrlE,
    'shift-tab' => l10n.terminalKeyShiftTab,
    'pgup' => l10n.terminalKeyPgUp,
    'pgdn' => l10n.terminalKeyPgDn,
    'pipe' => l10n.terminalKeyPipe,
    'tilde' => l10n.terminalKeyTilde,
    'slash' => l10n.terminalKeySlash,
    'hyphen' => l10n.terminalKeyHyphen,
    'underscore' => l10n.terminalKeyUnderscore,
    'backtick' => l10n.terminalKeyBacktick,
    _ => null,
  };
}

/// Screen 07: a blocked agent's own dialog, answered from the Lens with your keys (the sysop never answers it).
/// Each answer asks for the step-up first (the box needs it into a blocked agent); a cancelled one sends nothing.
class LensDialog extends ConsumerStatefulWidget {
  const LensDialog({super.key, required this.card, this.onSayAnotherWay});

  final AgentCard card;

  /// Once "Say another way…" has answered No: the screen opens its composer, straight to the agent, focused.
  final VoidCallback? onSayAnotherWay;

  @override
  ConsumerState<LensDialog> createState() => _LensDialogState();
}

class _LensDialogState extends ConsumerState<LensDialog> {
  final _words = TextEditingController();
  bool _busy = false;
  String? _line;
  bool _alarm = false;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  /// Sends [keys]; typed words go as their text, then an Enter of its own: the box refuses text and Enter together while a
  /// dialog is open (it would be a message, not an answer), so a typed answer is two sends under one step-up.
  Future<bool> _send(String keys, {bool words = false}) async {
    if (_busy || !mounted) return false;
    final l10n = context.l10n;
    final commands = ref.read(sysopCommandsProvider);
    final shown = words ? '$keys{Enter}' : keys;
    final question = l10n.stepUpSend(shown, widget.card.title);
    final ok = await commands.attest(
      reason: question,
      confirm: () async => mounted && await confirmExactly(context, question: question, action: shown),
    );
    if (!mounted) return false;
    if (!ok) {
      setState(() {
        _line = l10n.stepUpCancelled;
        _alarm = true;
      });
      return false;
    }
    setState(() {
      _busy = true;
      _line = null;
    });
    try {
      await commands.send(widget.card.agentId, input: true, text: keys, stepUp: true);
      if (words) await commands.send(widget.card.agentId, input: true, text: '{Enter}', stepUp: true);
      _words.clear();
      if (mounted) {
        _line = l10n.sentToTab;
        _alarm = false;
      }
      return true;
    } on CommandFailure catch (f) {
      if (mounted) {
        _line = context.failureWords(f.kind);
        _alarm = true;
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Responds to a structured L2 [dialog] with [option] (1-gesture, atomic `dialog_id`), asking for step-up first.
  Future<bool> _respondDialog(AgentDialog dialog, AgentDialogOption option, {String? shown}) async {
    if (_busy || !mounted) return false;
    final l10n = context.l10n;
    final commands = ref.read(sysopCommandsProvider);
    final label = shown ?? option.label;
    final question = l10n.stepUpSend(label, widget.card.title);
    final ok = await commands.attest(
      reason: question,
      confirm: () async => mounted && await confirmExactly(context, question: question, action: label),
    );
    if (!mounted) return false;
    if (!ok) {
      setState(() {
        _line = l10n.stepUpCancelled;
        _alarm = true;
      });
      return false;
    }
    setState(() {
      _busy = true;
      _line = null;
    });
    try {
      await commands.respondDialog(widget.card.agentId, option.id, dialogId: dialog.dialogId, stepUp: true);
      if (mounted) {
        _line = l10n.sentToTab;
        _alarm = false;
      }
      return true;
    } on CommandFailure catch (f) {
      if (mounted) {
        _line = context.failureWords(f.kind);
        _alarm = true;
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Its screen shows a permission dialog with a numbered Yes (Claude Code's `❯ 1. Yes`): Allow is `1`, No is Esc.
  static final _numberedYes = RegExp(r'^\s*(?:❯|>)?\s*1\.\s*Yes\b', multiLine: true);

  /// And its second choice allows for the session (`2. Yes, and don't ask again this session`): `2`.
  static final _sessionYes = RegExp(r'^\s*(?:❯|>)?\s*2\.\s*Yes\b.*\bsession\b', multiLine: true, caseSensitive: false);

  /// "Say another way…": the dialog answered No, then the composer opens, straight to the agent, to say what instead.
  Future<void> _sayAnotherWay(Future<bool> Function() no) async {
    ref.read(hapticsProvider).light();
    final onSay = widget.onSayAnotherWay;
    if (await no()) onSay?.call();
  }

  /// "More keys": the terminal's paged keys bar in a sheet, over the screen it types into, with a field for words. It
  /// closes by itself once the dialog is answered (the tab is no longer blocked).
  Future<void> _openKeys() async {
    ref.read(hapticsProvider).light();
    final agentId = widget.card.agentId;
    await showSbSheet<void>(
      context,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          context.l10n.lensDialogKeysTitle(widget.card.title),
          style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600, color: SbColors.of(context).text),
        ),
      ),
      builder: (sheet, _) => Consumer(
        builder: (sheet, ref, _) {
          final card = ref.watch(lensProvider(agentId))?.card;
          if (card == null || card.status != AgentStatus.blocked) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (sheet.mounted && (ModalRoute.of(sheet)?.isCurrent ?? false)) Navigator.of(sheet).pop();
            });
          }
          final unable = ref.watch(unableProvider);
          final can = unable == null && mounted;
          return SingleChildScrollView(
            key: const Key('dialog-keys-sheet'),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LensScreenText(agentId: agentId, height: 180, showHeader: false),
                const SizedBox(height: 12),
                LensKeyGrid(keyPrefix: 'key-', paged: true, onKey: can ? (k) => unawaited(_send(k)) : null),
                const SizedBox(height: 8),
                _InputBar(
                  fieldKey: const Key('dialog-words'),
                  controller: _words,
                  hint: sheet.l10n.blockedAnswerHint,
                  sendLabel: sheet.l10n.dockSend,
                  enabled: can,
                  onSubmitted: (text) => text.trim().isEmpty ? null : unawaited(_send(text.trim(), words: true)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = SbColors.of(context);
    final unable = ref.watch(unableProvider);
    final can = unable == null && !_busy;
    final card = widget.card;
    final dialog = card.dialog;
    final screen = ref.watch(screenProvider(card.agentId));
    final footer = _busy ? l10n.sending : (_line ?? (unable == null ? null : context.unableWords(unable)));
    void tapHint(String hint) => ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(hint), duration: const Duration(seconds: 2)));

    if (dialog != null && dialog.isStructured) {
      final primary =
          dialog.options.where((o) => o.tone == DialogOptionTone.primary).firstOrNull ?? dialog.options.first;
      final no = dialog.options.where((o) => o.id != primary.id && o.tone == DialogOptionTone.danger).firstOrNull;
      final session = dialog.options
          .where((o) => o.id != primary.id && o.id != no?.id && o.id.contains('session'))
          .firstOrNull;
      final extras = [
        for (final o in dialog.options)
          if (o.id != primary.id && o.id != no?.id && o.id != session?.id) o,
      ];
      return SbDecisionBlock(
        key: const Key('lens-dialog'),
        warn: true,
        question: dialog.title,
        command: dialog.detail ?? card.message,
        after: _Choices(
          canAnswer: can,
          onAllow: () => unawaited(_respondDialog(dialog, primary)),
          onSession: session == null ? null : () => unawaited(_respondDialog(dialog, session)),
          // No option to say No with: Esc, as the terminal's dialog takes it.
          onSayAnother: () => unawaited(
            _sayAnotherWay(() => no == null ? _send('{Esc}') : _respondDialog(dialog, no, shown: no.label)),
          ),
          onMoreKeys: _openKeys,
          onTapHint: tapHint,
          onHaptic: ref.read(hapticsProvider).play,
          extras: [
            for (final o in extras)
              OutlinedButton(
                key: Key('dialog-option-${o.id}'),
                onPressed: can ? () => unawaited(_respondDialog(dialog, o)) : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: c.text,
                  side: BorderSide(color: c.separatorStrong),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(o.label, style: SbTheme.sans(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
        footer: footer,
        footerAlarm: _alarm && !_busy && _line != null,
      );
    }

    final text = screen.lines.join('\n');
    final permission = _numberedYes.hasMatch(text);
    if (!permission) {
      return SbDecisionBlock(
        key: const Key('lens-dialog'),
        question: l10n.blockedAsks(card.title),
        detail: l10n.blockedHow,
        reasons: [?card.blockedKind],
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LensKeyGrid(keyPrefix: 'key-', onKey: can ? (k) => unawaited(_send(k)) : null),
            const SizedBox(height: 8),
            _InputBar(
              fieldKey: const Key('dialog-words'),
              controller: _words,
              hint: l10n.blockedAnswerHint,
              sendLabel: l10n.dockSend,
              enabled: can,
              onSubmitted: (text) => text.trim().isEmpty ? null : unawaited(_send(text.trim(), words: true)),
            ),
          ],
        ),
        footer: footer,
        footerAlarm: _alarm && !_busy && _line != null,
      );
    }
    // The gold prototype's risk card: the command, then the dialog's own choices as the terminal numbers them.
    return SbDecisionBlock(
      key: const Key('lens-dialog'),
      warn: true,
      question: l10n.permissionInTerminal,
      command: card.message,
      after: _Choices(
        canAnswer: can,
        onAllow: () => unawaited(_send('1')),
        onSession: _sessionYes.hasMatch(text) ? () => unawaited(_send('2')) : null,
        onSayAnother: () => unawaited(_sayAnotherWay(() => _send('{Esc}'))),
        onMoreKeys: _openKeys,
        onTapHint: tapHint,
        onHaptic: ref.read(hapticsProvider).play,
      ),
      footer: footer,
      footerAlarm: _alarm && !_busy && _line != null,
    );
  }
}

/// A permission dialog's choices, one under the other at a thumb's 48: Hold to allow, Allow for this session (held too)
/// when the dialog offers it, the dialog's other options, Say another way…, and More keys.
class _Choices extends StatelessWidget {
  const _Choices({
    required this.canAnswer,
    required this.onAllow,
    required this.onSession,
    required this.onSayAnother,
    required this.onMoreKeys,
    required this.onTapHint,
    required this.onHaptic,
    this.extras = const [],
  });

  final bool canAnswer;
  final VoidCallback onAllow;
  final VoidCallback? onSession;
  final VoidCallback onSayAnother;
  final VoidCallback onMoreKeys;
  final ValueChanged<String> onTapHint;
  final SbHapticCallback onHaptic;
  final List<Widget> extras;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    Widget held(Key key, String label, String hint, VoidCallback onConfirmed, {required bool strong}) => SizedBox(
      height: 48,
      child: SbHoldButton(
        key: key,
        label: label,
        hint: hint,
        background: strong ? c.accentBg : c.surface,
        foreground: c.text,
        fillColor: c.accent.withValues(alpha: strong ? 0.65 : 0.45),
        borderColor: c.accent.withValues(alpha: strong ? 0.45 : 0.25),
        onConfirmed: canAnswer ? onConfirmed : null,
        onTapHint: () => onTapHint(hint),
        onHaptic: onHaptic,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        held(const Key('decision-primary'), l10n.holdToAllow, l10n.holdToAllow, onAllow, strong: true),
        if (onSession != null) ...[
          const SizedBox(height: 8),
          held(
            const Key('dialog-allow-session'),
            l10n.lensDialogAllowSession,
            l10n.lensDialogHoldSession,
            onSession!,
            strong: false,
          ),
        ],
        for (final e in extras) ...[const SizedBox(height: 8), e],
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('dialog-say-another'),
          onPressed: canAnswer ? onSayAnother : null,
          style: FilledButton.styleFrom(
            backgroundColor: c.surface,
            foregroundColor: c.text,
            disabledBackgroundColor: c.surface,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
            elevation: 0,
          ),
          child: Text(l10n.lensDialogSayAnother),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          key: const Key('dialog-more-keys'),
          onPressed: onMoreKeys,
          style: TextButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: c.accentBright,
            textStyle: SbTheme.sans(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          icon: const Icon(Icons.keyboard_outlined, size: 20),
          label: Text(l10n.moreKeys),
        ),
      ],
    );
  }
}

/// A key of the bar: 40 high, mono 12 · 600, on the quiet button's colour. Repeats while held when [repeatable].
class _KeyButton extends StatefulWidget {
  const _KeyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.semantics,
    this.repeatable = false,
    this.accent = false,
  });

  final String label;
  final VoidCallback? onPressed;

  /// What a screen reader says when the label is a sign (an arrow, ^C).
  final String? semantics;

  /// When true, holding the key fires [onPressed] repeatedly until released.
  final bool repeatable;

  /// Subtle accent tint (used for the pinned Paste key).
  final bool accent;

  @override
  State<_KeyButton> createState() => _KeyButtonState();
}

class _KeyButtonState extends State<_KeyButton> {
  Timer? _repeat;

  void _startRepeat() {
    final cb = widget.onPressed;
    if (!widget.repeatable || cb == null) return;
    _repeat?.cancel();
    cb();
    _repeat = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (!mounted || widget.onPressed == null) {
        _stopRepeat();
        return;
      }
      widget.onPressed!();
    });
  }

  void _stopRepeat() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final button = FilledButton(
      onPressed: widget.onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: widget.accent ? c.surfaceRaised : c.quiet,
        foregroundColor: widget.accent ? c.accentBright : c.text,
        disabledBackgroundColor: c.quiet,
        disabledForegroundColor: c.textDim,
        minimumSize: const Size(0, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap, // 40 is the key: no invisible margin around it
        padding: const EdgeInsets.symmetric(horizontal: 2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: widget.accent ? BorderSide(color: c.separatorStrong) : BorderSide.none,
        ),
        textStyle: SbTheme.mono(fontSize: 12, fontWeight: FontWeight.w600),
        elevation: 0,
      ),
      // Large text shrinks a key's word to fit its key rather than cut it ("Esc", not "E").
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(widget.label, semanticsLabel: widget.semantics, maxLines: 1, softWrap: false),
      ),
    );
    if (!widget.repeatable) return button;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onLongPressStart: (_) => _startRepeat(),
      onLongPressEnd: (_) => _stopRepeat(),
      onLongPressCancel: _stopRepeat,
      child: button,
    );
  }
}

/// What you type into the tab, as a terminal's prompt: `›`, the line, and Send (an arrow) when there is text; 44 high on
/// the quiet colour.
class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.fieldKey,
    required this.controller,
    required this.hint,
    required this.sendLabel,
    required this.enabled,
    required this.onSubmitted,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String hint;
  final String sendLabel;
  final bool enabled;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(color: c.quiet, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Text(
              '›',
              style: SbTheme.mono(fontSize: 14, fontWeight: FontWeight.w700, color: c.accentBright),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: fieldKey,
              controller: controller,
              enabled: enabled,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.send,
              onSubmitted: onSubmitted,
              cursorColor: c.accent,
              textAlignVertical: TextAlignVertical.center,
              style: SbTheme.mono(fontSize: 12.5, height: 19 / 12.5, color: c.text),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: InputBorder.none,
                hintText: hint,
                hintMaxLines: 1,
                hintStyle: SbTheme.mono(fontSize: 12.5, height: 19 / 12.5, color: c.textDim),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final can = enabled && controller.text.trim().isNotEmpty;
              return IconButton(
                key: Key('${(fieldKey as ValueKey<String>).value}-send'),
                tooltip: sendLabel,
                constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                padding: EdgeInsets.zero,
                onPressed: can ? () => onSubmitted(controller.text) : null,
                icon: SbIcon('send', color: can ? c.accentBright : c.textDim),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A line that is only a horizontal rule (`────`, `━━━`, `═══`, `╌╌╌`): a terminal draws it the width of its window, and
/// on a phone it wraps into a block of lines. The Lens takes it as the break it means.
final _rule = RegExp(r'^[\s─━═╌┄┈╍┅┉\-_]{8,}$');

/// A screen as the Lens shows it: without the blank lines a full-screen agent pads it with (Claude Code leaves dozens
/// above its prompt), at the top and the bottom, a rule taken as a blank line, and a run of blank lines kept to one.
List<String> tidyScreen(List<String> lines) {
  final out = <String>[];
  var blank = 0;
  for (final line in lines) {
    if (line.trim().isEmpty || _rule.hasMatch(line)) {
      blank++;
      continue;
    }
    if (out.isNotEmpty && blank > 0) out.add('');
    blank = 0;
    out.add(line);
  }
  return out;
}
