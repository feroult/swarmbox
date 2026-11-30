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
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: SbTheme.mono(fontSize: 10.5, height: 16 / 10.5, color: c.textDim).copyWith(letterSpacing: 1.05),
          ),
        ),
        ?trailing,
      ],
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
        else
          Opacity(
            opacity: summary.stale ? 0.55 : 1,
            child: Text.rich(
              TextSpan(
                text: summary.text,
                children: [
                  if (summary.stale)
                    TextSpan(
                      text: '  ${l10n.summaryStale}',
                      style: SbTheme.mono(fontSize: 11, color: c.textDim),
                    ),
                ],
              ),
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
        if (canAsk || _line != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              if (canAsk)
                InkWell(
                  key: const Key('lens-refresh'),
                  onTap: _refresh,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 32),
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
        ],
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
  const LensScreenText({super.key, required this.agentId});

  final String agentId;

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
        LensSectionHead(
          label: l10n.screenHeader,
          trailing: Text(
            screen.failed && screen.loaded ? l10n.screenFailed : l10n.screenRedacted,
            style: SbTheme.mono(fontSize: 10.5, height: 16 / 10.5, color: screen.failed ? c.danger : c.textDim),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          constraints: const BoxConstraints(maxHeight: 320),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(12)),
          child: note != null
              ? Text(
                  note,
                  style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textDim),
                )
              : SingleChildScrollView(
                  reverse: true, // the newest lines in view
                  child: SelectableText(
                    screen.lines.join('\n'), // mono 11/16: the screen, as it is
                    key: const Key('lens-screen-text'),
                    style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textMuted),
                  ),
                ),
        ),
      ],
    );
  }
}

/// The keys an agent's dialog is answered with (screen 07): what is shown, what is typed. A picker without numbers (Claude
/// Code's "trust this folder") is answered with the arrows and Enter.
const _dialogKeys = <(String, String)>[
  ('1', '1'),
  ('2', '2'),
  ('3', '3'),
  ('y', 'y'),
  ('n', 'n'),
  ('up', '{Up}'),
  ('down', '{Down}'),
  ('enter', '{Enter}'),
  ('esc', '{Esc}'),
];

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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (name, keys) in _dialogKeys)
                _KeyButton(
                  key: Key('key-$name'),
                  label: switch (name) {
                    'enter' => l10n.keyEnter,
                    'esc' => l10n.keyEsc,
                    'up' => '↑',
                    'down' => '↓',
                    _ => name,
                  },
                  onPressed: can ? () => _send(keys) : null,
                ),
            ],
          ),
          const SizedBox(height: 12),
          _Field(
            fieldKey: const Key('dialog-words'),
            controller: _words,
            hint: l10n.blockedAnswerHint,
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
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w600),
        elevation: 0,
      ),
      child: Text(label),
    );
  }
}

/// A one-line field on the quiet colour, 44 high.
class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.controller,
    required this.hint,
    required this.enabled,
    required this.onSubmitted,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String hint;
  final bool enabled;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(color: c.quiet, borderRadius: BorderRadius.circular(12)),
      child: TextField(
        key: fieldKey,
        controller: controller,
        enabled: enabled,
        textInputAction: TextInputAction.send,
        onSubmitted: onSubmitted,
        cursorColor: c.accent,
        style: SbTheme.mono(fontSize: 12.5, color: c.text),
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          hintText: hint,
          hintStyle: SbTheme.mono(fontSize: 12.5, color: c.textDim),
        ),
      ),
    );
  }
}

/// A line to run in the tab (`send` mode run), when it is not blocked: what you type goes to the tab as yours.
class LensRun extends ConsumerStatefulWidget {
  const LensRun({super.key, required this.agentId});

  final String agentId;

  @override
  ConsumerState<LensRun> createState() => _LensRunState();
}

class _LensRunState extends ConsumerState<LensRun> {
  final _line = TextEditingController();
  bool _busy = false;
  String? _said;
  bool _alarm = false;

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
    final line = _busy ? l10n.sending : (_said ?? (unable == null ? null : context.unableWords(unable)));
    return Column(
      key: const Key('lens-run'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Field(
          fieldKey: const Key('run-line'),
          controller: _line,
          hint: l10n.runHint,
          enabled: unable == null && !_busy,
          onSubmitted: (text) => unawaited(_run(text)),
        ),
        // The keys, for a dialog the agent does not report as blocked (a first-run question, a picker): sent as they are.
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (name, keys) in _dialogKeys)
              _KeyButton(
                key: Key('run-key-$name'),
                label: switch (name) {
                  'enter' => l10n.keyEnter,
                  'esc' => l10n.keyEsc,
                  'up' => '↑',
                  'down' => '↓',
                  _ => name,
                },
                onPressed: unable == null && !_busy ? () => unawaited(_run(keys, keys: true)) : null,
              ),
          ],
        ),
        if (line != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              line,
              style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: _alarm && !_busy ? c.danger : c.textDim),
            ),
          ),
      ],
    );
  }
}
