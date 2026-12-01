import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/domain/agent_card.dart';
import '../../common/presentation/step_up_sheet.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/lens_provider.dart';
import '../application/screen_poller.dart';
import '../domain/lens.dart';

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

/// The sysop's reading (design.css `.reading`; sysop-first-design §5): its summary of the tab, how old and why, dimmed
/// with "before your last request" when stale; Refresh asks for one now.
class LensSummary extends ConsumerStatefulWidget {
  const LensSummary({super.key, required this.lens});

  final Lens lens;

  @override
  ConsumerState<LensSummary> createState() => _LensSummaryState();
}

class _LensSummaryState extends ConsumerState<LensSummary> {
  String? _line;
  bool _alarm = false;

  Future<void> _refresh() async {
    setState(() => _line = null);
    try {
      await ref.read(sysopCommandsProvider).requestSummary(widget.lens.card.agentId);
      if (mounted) {
        setState(() {
          _line = context.l10n.summaryAsked;
          _alarm = false;
        });
      }
    } on CommandFailure catch (f) {
      if (mounted) {
        setState(() {
          _line = context.failureWords(f.kind);
          _alarm = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final summary = widget.lens.card.summary;
    final age = ref.watch(elapsedProvider(summary?.at));
    final unable = ref.watch(unableProvider);
    final canAsk = ref.watch(canSummarizeProvider) && unable == null;
    final meta = summary == null || age == null
        ? null
        : l10n.summaryMeta(_age(context, age), l10n.summaryCause(summary.cause.name));
    return Column(
      key: const Key('lens-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LensSectionHead(
          label: l10n.summaryHeader,
          trailing: meta == null
              ? null
              : Text(
                  meta,
                  style: SbTheme.mono(fontSize: 10.5, height: 16 / 10.5, color: c.textDim),
                ),
        ),
        const SizedBox(height: 8),
        if (summary == null)
          Text(
            l10n.summaryNone,
            style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
          )
        else ...[
          Opacity(
            opacity: summary.stale ? 0.55 : 1,
            child: Text(
              summary.text,
              key: const Key('lens-summary-text'),
              // Prose: sans 14/21, in the colour of what it asks of you.
              style: SbTheme.sans(
                fontSize: 14,
                height: 21 / 14,
                color: switch (summary.attention) {
                  Attention.waiting => c.warning,
                  Attention.failed => c.danger,
                  Attention.review || Attention.none => c.text,
                },
              ),
            ),
          ),
          // Stale: said on a line of its own, never wrapped into the prose.
          if (summary.stale)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.summaryStale,
                key: const Key('lens-summary-stale'),
                style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
              ),
            ),
        ],
        if (canAsk || _line != null) ...[
          const SizedBox(height: 2),
          Row(
            children: [
              if (canAsk)
                InkWell(
                  key: const Key('lens-refresh'),
                  onTap: _refresh,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SbIcon('refresh-sm', color: c.accentBright),
                        const SizedBox(width: 6),
                        Text(l10n.summaryRefresh, style: SbTheme.mono(fontSize: 11.5, color: c.accentBright)),
                      ],
                    ),
                  ),
                ),
              if (canAsk && _line != null) const SizedBox(width: 12),
              if (_line != null)
                Expanded(
                  child: Text(
                    _line!,
                    style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: _alarm ? c.danger : c.textDim),
                  ),
                ),
            ],
          ),
        ] else
          // Without Refresh's row (44, for a finger), the same room before the next block.
          const SizedBox(height: 12),
      ],
    );
  }
}

String _age(BuildContext context, Duration d) {
  final l10n = context.l10n;
  if (d.inHours > 0) return l10n.ageHours(d.inHours);
  if (d.inMinutes > 0) return l10n.ageMinutes(d.inMinutes);
  return l10n.ageSeconds(d.inSeconds);
}

/// The tab's screen, redacted, in mono on the terminal's well (sysop-first-design §3.9): read every 2 s while the Lens
/// is the screen in front and the app is in the foreground, never otherwise; the newest lines at the bottom.
class LensScreenText extends ConsumerStatefulWidget {
  const LensScreenText({super.key, required this.agentId, this.height = 280, this.showHeader = true});

  final String agentId;

  /// Its well's height: the Lens gives it most of the room.
  final double height;

  /// Whether to render the `SCREEN / redacted` header above the terminal well.
  final bool showHeader;

  @override
  ConsumerState<LensScreenText> createState() => _LensScreenTextState();
}

class _LensScreenTextState extends ConsumerState<LensScreenText> {
  late final AppLifecycleListener _lifecycle;
  late final ScreenPoller _poller;
  bool _front = true;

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

  void _update() => _poller.watch(on: _front && _foreground);

  @override
  void dispose() {
    _lifecycle.dispose();
    _poller.watch(on: false);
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
        // The terminal stays Mocha in both themes, as in the Studio (design: TYPE and colour).
        Theme(
          data: SbTheme.dark(),
          child: Builder(
            builder: (context) {
              final c = SbColors.of(context);
              return Container(
                key: const Key('lens-screen-well'),
                // As tall as what it shows, up to the room the Lens gives it: a short screen is not a tall empty well.
                constraints: BoxConstraints(minHeight: 96, maxHeight: widget.height),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                // Opaque: the well is a shade over Mocha's background, whatever lies under it.
                decoration: BoxDecoration(
                  color: Color.alphaBlend(c.sunken, c.background),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: note != null
                    ? Align(
                        alignment: Alignment.bottomLeft,
                        heightFactor: 1,
                        child: Text(
                          note,
                          style: SbTheme.mono(fontSize: 12, height: 17 / 12, color: c.textDim),
                        ),
                      )
                    : SingleChildScrollView(
                        reverse: true, // the newest lines in view, at the bottom, as in a terminal
                        child: SizedBox(
                          width: double.infinity,
                          child: SelectableText(
                            tidyScreen(screen.lines).join('\n'), // mono 12/17: the screen, its padding trimmed
                            key: const Key('lens-screen-text'),
                            style: SbTheme.mono(fontSize: 12, height: 17 / 12, color: c.textMuted),
                          ),
                        ),
                      ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The keys an agent's dialog is answered with (screen 07), in two balanced rows: what is shown, what is typed. A picker
/// without numbers (Claude Code's "trust this folder") is answered with the arrows and Enter.
const _keyRows = <List<(String, String)>>[
  [('1', '1'), ('2', '2'), ('3', '3'), ('y', 'y'), ('n', 'n')],
  [('up', '{Up}'), ('down', '{Down}'), ('enter', '{Enter}'), ('esc', '{Esc}')],
];

/// The keys as an even grid: each row's keys share its width, 44 high, 8 apart; never a key alone on a line.
class LensKeyGrid extends StatelessWidget {
  const LensKeyGrid({super.key, required this.keyPrefix, required this.onKey});

  /// The keys' own keys' prefix (`key-`, `run-key-`), for tests.
  final String keyPrefix;

  /// What a key sends; null: the keys are disabled.
  final ValueChanged<String>? onKey;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      key: Key('${keyPrefix}grid'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (r, row) in _keyRows.indexed) ...[
          if (r > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, (name, keys)) in row.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _KeyButton(
                    key: Key('$keyPrefix$name'),
                    label: switch (name) {
                      'enter' => l10n.keyEnter,
                      'esc' => l10n.keyEsc,
                      'up' => '↑',
                      'down' => '↓',
                      _ => name,
                    },
                    onPressed: onKey == null ? null : () => onKey!(keys),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// Screen 07: a blocked agent's own dialog, answered from the Lens with your keys (the sysop never answers it).
/// Each answer asks for the step-up first (the box needs it into a blocked agent); a cancelled one sends nothing.
class LensDialog extends ConsumerStatefulWidget {
  const LensDialog({super.key, required this.card});

  final AgentCard card;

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
  Future<void> _send(String keys, {bool words = false}) async {
    if (_busy) return;
    final l10n = context.l10n;
    final commands = ref.read(sysopCommandsProvider);
    final shown = words ? '$keys{Enter}' : keys;
    final question = l10n.stepUpSend(shown, widget.card.title);
    final ok = await commands.attest(
      reason: question,
      confirm: () async => mounted && await confirmExactly(context, question: question, action: shown),
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _line = l10n.stepUpCancelled;
        _alarm = true;
      });
      return;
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
    } on CommandFailure catch (f) {
      if (mounted) {
        _line = context.failureWords(f.kind);
        _alarm = true;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final unable = ref.watch(unableProvider);
    final can = unable == null && !_busy;
    final card = widget.card;
    return SbDecisionBlock(
      key: const Key('lens-dialog'),
      question: l10n.blockedAsks(card.title),
      detail: l10n.blockedHow,
      reasons: [?card.blockedKind],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LensKeyGrid(keyPrefix: 'key-', onKey: can ? _send : null),
          const SizedBox(height: 8),
          _InputBar(
            fieldKey: const Key('dialog-words'),
            controller: _words,
            hint: l10n.blockedAnswerHint,
            sendLabel: l10n.dockSend,
            enabled: can,
            onSubmitted: (text) => text.trim().isEmpty ? null : _send(text.trim(), words: true),
          ),
        ],
      ),
      footer: _busy ? l10n.sending : (_line ?? (unable == null ? null : context.unableWords(unable))),
      footerAlarm: _alarm && !_busy && _line != null,
    );
  }
}

/// A key of the dialog: 44 high (a finger's), mono 13 · 600, on the quiet button's colour.
class _KeyButton extends StatelessWidget {
  const _KeyButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: c.quiet,
        foregroundColor: c.text,
        disabledBackgroundColor: c.quiet,
        disabledForegroundColor: c.textDim,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap, // 44 is the key: no invisible margin around it
        padding: const EdgeInsets.symmetric(horizontal: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w600),
        elevation: 0,
      ),
      child: Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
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
      constraints: const BoxConstraints(minHeight: 44),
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
              style: SbTheme.mono(fontSize: 12.5, height: 19 / 12.5, color: c.text),
              decoration: InputDecoration(
                isCollapsed: true,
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

/// A line to run in the tab (`send` mode run), when it is not blocked: what you type goes to the tab as yours, right
/// under its screen. The keys (for a dialog the agent does not report as blocked: a first-run question, a picker) are
/// folded behind Keys, and open by themselves when the sysop says the agent waits for an answer ([keysOpen]).
class LensRun extends ConsumerStatefulWidget {
  const LensRun({super.key, required this.agentId, this.keysOpen = false});

  final String agentId;
  final bool keysOpen;

  @override
  ConsumerState<LensRun> createState() => _LensRunState();
}

class _LensRunState extends ConsumerState<LensRun> {
  final _line = TextEditingController();
  bool _busy = false;
  String? _said;
  bool _alarm = false;

  /// Opened or closed by the person; null: as [LensRun.keysOpen] says.
  bool? _keys;

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  Future<void> _run(String text, {bool keys = false}) async {
    if (_busy || text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _said = null;
    });
    try {
      await ref.read(sysopCommandsProvider).send(widget.agentId, input: keys, text: keys ? text : text.trim());
      if (!keys) _line.clear();
      if (mounted) {
        _said = context.l10n.sentToTab;
        _alarm = false;
      }
    } on CommandFailure catch (f) {
      if (mounted) {
        _said = context.failureWords(f.kind);
        _alarm = true;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final unable = ref.watch(unableProvider);
    final can = unable == null && !_busy;
    final open = _keys ?? widget.keysOpen;
    final line = _busy ? l10n.sending : (_said ?? (unable == null ? null : context.unableWords(unable)));
    return Column(
      key: const Key('lens-run'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _InputBar(
                fieldKey: const Key('run-line'),
                controller: _line,
                hint: l10n.runHint,
                sendLabel: l10n.runSend,
                enabled: can,
                onSubmitted: (text) => unawaited(_run(text)),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              toggled: open,
              label: l10n.keysToggle,
              excludeSemantics: true,
              child: GestureDetector(
                key: const Key('run-keys-toggle'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _keys = !open),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: open ? c.accentBg : c.quiet,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SbIcon('keys-sm', size: 16, color: open ? c.accentBright : c.textMuted),
                      const SizedBox(width: 6),
                      Text(
                        l10n.keysToggle, // mono 12 · 600
                        style: SbTheme.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: open ? c.accentBright : c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        if (open) ...[
          const SizedBox(height: 8),
          LensKeyGrid(keyPrefix: 'run-key-', onKey: can ? (keys) => unawaited(_run(keys, keys: true)) : null),
        ],
        if (line != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              line,
              key: const Key('run-line-state'),
              style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: _alarm && !_busy ? c.danger : c.textDim),
            ),
          ),
      ],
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
