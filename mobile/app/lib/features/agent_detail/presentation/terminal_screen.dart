import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/domain/agent_card.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../common/presentation/link_sheet.dart';
import '../../common/presentation/step_up_sheet.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/command_words.dart';
import '../../voice/application/speak_controller.dart';
import '../../voice/domain/speech.dart';
import '../application/lens_provider.dart';
import '../application/screen_poller.dart';
import '../domain/lens.dart';
import '../domain/terminal_links.dart';
import 'lens_sections.dart';
import 'terminal_link_hits.dart';

/// The terminal's text: mono 12 on 17, as the Lens's screen.
const _fontSize = 12.0;
const _lineHeight = 17.0;
const _pad = EdgeInsets.fromLTRB(8, 6, 8, 6);

/// A tab's terminal, as much of the screen as the phone gives: a one-line head, the screen, the Studio's touch keys and
/// a field to type. The box sizes the tab's PTY to what fits here (`PUT /agents/{id}/size`), so the program lays itself
/// out for the phone, and this phone is the terminal's active device until it leaves. A shell opens straight into it;
/// an agent's opens from its `>_` and its preview.
class TerminalScreen extends ConsumerStatefulWidget {
  const TerminalScreen({super.key, required this.agentId});

  final String agentId;

  @override
  ConsumerState<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends ConsumerState<TerminalScreen> {
  final _cmd = TextEditingController();
  final _cmdFocus = FocusNode();
  late final AppLifecycleListener _lifecycle;
  late final ScreenPoller _poller;
  late final SysopCommands _commands;
  int _pending = 0;
  String? _error;

  /// What fits now, what the box was last told, and the timers that tell it (a pause after a change; a renewal).
  (int, int)? _fits;
  (int, int)? _told;
  Timer? _sizeTimer;
  Timer? _renew;

  /// The first size was told and the program had a moment to redraw for it: until then, the loader (as the Studio
  /// masks a resize), not a screen laid out for another width.
  bool _ready = false;
  Timer? _settle;

  /// The commands typed and not yet confirmed by the box (~3 s each), sent one after the other.
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    _poller = ref.read(screenProvider(widget.agentId).notifier);
    _commands = ref.read(sysopCommandsProvider);
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _watch());
    _renew = Timer.periodic(const Duration(seconds: 25), (_) => _hold());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watch();
  }

  void _watch() {
    final state = WidgetsBinding.instance.lifecycleState;
    final foreground = state == null || state == AppLifecycleState.resumed;
    final front = ModalRoute.of(context)?.isCurrent ?? true;
    _poller.watch(this, on: front && foreground, fast: true);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _poller.watch(this, on: false);
    _sizeTimer?.cancel();
    _renew?.cancel();
    _settle?.cancel();
    if (_told != null) unawaited(_commands.releaseSize(widget.agentId).catchError((Object _) {}));
    _cmd.dispose();
    _cmdFocus.dispose();
    super.dispose();
  }

  /// The terminal's room changed (the phone turned, its keyboard opened): tell the box once it settles.
  void _fit(int cols, int rows) {
    if (_fits == (cols, rows)) return;
    _fits = (cols, rows);
    _sizeTimer?.cancel();
    _sizeTimer = Timer(Duration(milliseconds: _told == null ? 0 : 350), _hold);
  }

  void _hold() {
    final fits = _fits;
    if (fits == null || !mounted) return;
    _told = fits;
    unawaited(
      _commands
          .holdSize(widget.agentId, fits.$1, fits.$2)
          .then((_) => _poller.poke())
          .catchError((Object _) {})
          .whenComplete(() {
            if (_ready || !mounted) return;
            _settle ??= Timer(const Duration(milliseconds: 700), () {
              if (mounted) setState(() => _ready = true);
            });
          }),
    );
  }

  /// The field takes the focus and the phone shows its keyboard (a tap on the screen, as on a terminal).
  void _typeHere() {
    if (_cmdFocus.hasFocus) {
      unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
    } else {
      _cmdFocus.requestFocus();
    }
  }

  /// A link of the screen tapped: it opens (a URL in the app's browser view; a path in the viewer, or its sheet); a
  /// relative path is read from the tab's folder.
  void _tapLink(LinkHit hit) => unawaited(
    tapLink(
      context,
      hit.link,
      cwd: ref.read(lensProvider(widget.agentId))?.cwd,
      agentId: widget.agentId,
      anchor: hit.rect,
    ),
  );

  /// A link of the screen held: a haptic and its action sheet.
  void _holdLink(LinkHit hit) => unawaited(
    longPressLink(
      context,
      hit.link,
      cwd: ref.read(lensProvider(widget.agentId))?.cwd,
      agentId: widget.agentId,
      anchor: hit.rect,
    ),
  );

  /// Into a blocked agent, what is typed answers its own dialog: the box wants the step-up for it. Null: not given.
  Future<bool?> _stepUp(AgentCard card, String shown) async {
    if (card.isShell || card.status != AgentStatus.blocked) return false;
    final question = context.l10n.stepUpSend(shown, card.title);
    final ok = await _commands.attest(
      reason: question,
      confirm: () async => mounted && await confirmExactly(context, question: question, action: shown),
    );
    if (!mounted) return null;
    if (!ok) setState(() => _error = context.l10n.stepUpCancelled);
    return ok ? true : null;
  }

  /// A line typed in the field: it leaves the field at once, so the next one can be typed (and sent: it waits its turn,
  /// never dropped) while the box confirms this one; it comes back if it was not sent.
  Future<void> _run(AgentCard card, String text) async {
    if (text.isEmpty) return;
    final stepUp = await _stepUp(card, text);
    if (stepUp == null) return;
    _cmd.clear();
    setState(() {
      _pending++;
      _error = null;
    });
    return _queue = _queue.then((_) async {
      try {
        await _commands.send(widget.agentId, input: false, text: text, stepUp: stepUp);
        _poller.poke();
      } on CommandFailure catch (f) {
        if (mounted) {
          _error = context.failureWords(f.kind);
          if (_cmd.text.isEmpty) {
            _cmd.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }
        }
      } finally {
        if (mounted) setState(() => _pending--);
      }
    });
  }

  /// A key (Ctrl+C, Esc, the arrows...): never waits for a line still being confirmed, as in a terminal.
  Future<void> _key(AgentCard card, String keys) async {
    final stepUp = await _stepUp(card, keys);
    if (stepUp == null) return;
    setState(() => _error = null);
    try {
      await _commands.send(widget.agentId, input: true, text: keys, stepUp: stepUp);
      _poller.poke();
    } on CommandFailure catch (f) {
      if (mounted) setState(() => _error = context.failureWords(f.kind));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lens = ref.watch(lensProvider(widget.agentId));
    final unable = ref.watch(unableProvider);
    final l10n = context.l10n;
    // The terminal follows the flavour (its palette is the theme's SbTermPalette): the whole screen with it.
    return Theme(
      data: Theme.of(context),
      child: Builder(
        builder: (context) {
          final c = SbColors.of(context);
          final card = lens?.card;
          final canSend = unable == null && card != null;
          final shell = card?.isShell ?? false;
          final speech = ref.watch(speakProvider);
          final speak = ref.read(speakProvider.notifier);
          final speakUnable = ref.watch(speakUnableProvider);
          final voiceLine = switch (speech) {
            SpeechDone(:final outcome) =>
              outcome == SpeechOutcome.denied
                  ? '${l10n.voiceOutcome(outcome.name)}. ${l10n.voiceDeniedHow}'
                  : l10n.voiceOutcome(outcome.name),
            _ => null,
          };
          final line =
              _error ??
              voiceLine ??
              (unable != null ? context.unableWords(unable) : (_pending > 0 ? l10n.sending : null));
          return Scaffold(
            key: const Key('terminal-screen'),
            backgroundColor: c.background,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Head(agentId: widget.agentId, card: card, cwd: lens?.cwd),
                  Expanded(
                    // The line (sending, refused, offline) over the screen's foot, never beside it: the terminal keeps
                    // its rows, and the program is not resized for a word.
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: card == null
                              ? Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Text(
                                    l10n.tabClosed,
                                    style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
                                  ),
                                )
                              : _Screen(
                                  agentId: widget.agentId,
                                  onFit: _fit,
                                  ready: _ready,
                                  onTap: _typeHere,
                                  onLink: _tapLink,
                                  onHoldLink: _holdLink,
                                ),
                        ),
                        if (line != null)
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: c.surfaceRaised,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: c.separatorStrong),
                              ),
                              child: Text(
                                line,
                                key: const Key('shell-line'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: SbTheme.mono(
                                  fontSize: 11,
                                  color: _error != null ? c.danger : (unable != null ? c.warning : c.textDim),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Speaking (to the sysop, about this tab: it types for you) takes the keys' place while it listens.
                  if (speech case SpeechRecording(:final elapsed, :final levels, :final discarding))
                    SbInlineVoiceBar(
                      label: discarding ? l10n.voiceDiscarding : l10n.voiceListening,
                      time: l10n.voiceTime(elapsed.inMinutes, (elapsed.inSeconds % 60).toString().padLeft(2, '0')),
                      hint: l10n.voiceHint,
                      discardLabel: l10n.voiceDiscard,
                      sendLabel: l10n.voiceSendArrow,
                      target: card == null ? null : SbTarget(sprite: card.sprite, name: card.title),
                      levels: levels,
                      discarding: discarding,
                      onDiscard: () => speak.release(discard: true),
                      onSend: speak.release,
                    )
                  else if (speech is SpeechSending)
                    SbTranscribingBar(label: l10n.voiceTranscribing)
                  else
                    Container(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                      decoration: BoxDecoration(
                        color: c.surface,
                        border: Border(top: BorderSide(color: c.separator)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LensKeyGrid(
                            keyPrefix: 'shell-key-',
                            onKey: canSend ? (keys) => unawaited(_key(card, keys)) : null,
                          ),
                          const SizedBox(height: 6),
                          _Field(
                            controller: _cmd,
                            focusNode: _cmdFocus,
                            // Never disabled while the tab is there: a disabled field drops its focus and the phone
                            // its keyboard (a moment offline would close it); a line that cannot go says why.
                            enabled: card != null,
                            canSend: canSend,
                            shell: shell,
                            hint: shell ? l10n.basicShellPrompt : l10n.terminalTypeAgent(card?.title ?? ''),
                            sendLabel: l10n.dockSend,
                            speakLabel: l10n.speak,
                            speakEnabled: speakUnable == null,
                            onSpeak: () {
                              if (speakUnable != null) {
                                setState(() => _error = context.unableWords(speakUnable));
                              } else {
                                setState(() => _error = null);
                                speak.press(agentHint: widget.agentId);
                              }
                            },
                            onSubmitted: (v) {
                              if (unable != null) {
                                setState(() => _error = context.unableWords(unable));
                              } else if (card != null) {
                                unawaited(_run(card, v.trim()));
                              }
                              // The focus (and the phone's keyboard) back in the field, for the next line.
                              _cmdFocus.requestFocus();
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One line: back, the tab's sprite, its title and folder; an agent's state as its dot.
class _Head extends StatelessWidget {
  const _Head({required this.agentId, required this.card, required this.cwd});

  final String agentId;
  final AgentCard? card;
  final String? cwd;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final card = this.card;
    return Container(
      height: 44,
      padding: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.separator)),
      ),
      child: Row(
        children: [
          const BackToSysop(),
          SbSprite(card?.sprite ?? 'shell', size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: card?.title ?? agentId,
                    style: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w700, color: c.text),
                  ),
                  if (cwd != null)
                    TextSpan(
                      text: '  $cwd',
                      style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                    ),
                ],
              ),
              key: const Key('lens-title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (card != null && !card.isShell) ...[
            const SizedBox(width: 8),
            SbStateDot(switch (card.status) {
              AgentStatus.working => SbDot.working,
              AgentStatus.blocked => SbDot.blocked,
              AgentStatus.done => SbDot.done,
              AgentStatus.error => SbDot.error,
              _ => SbDot.idle,
            }),
          ],
        ],
      ),
    );
  }
}

/// The screen, the whole room it has: how many columns and rows of the terminal's type fit it go to [onFit].
class _Screen extends ConsumerStatefulWidget {
  const _Screen({
    required this.agentId,
    required this.onFit,
    required this.ready,
    required this.onTap,
    required this.onLink,
    required this.onHoldLink,
  });

  final String agentId;

  /// A tap on the screen (not a drag, not a long press to select) that misses its links: type here.
  final VoidCallback onTap;

  /// A tap on a link (a URL, a path) of the screen.
  final ValueChanged<LinkHit> onLink;

  /// A long press on a link (one elsewhere selects text, as the system does).
  final ValueChanged<LinkHit> onHoldLink;

  /// The PTY was sized for this screen: until then the loader.
  final bool ready;
  final void Function(int cols, int rows) onFit;

  @override
  ConsumerState<_Screen> createState() => _ScreenState();
}

class _ScreenState extends ConsumerState<_Screen> {
  /// Wraps the screen's text: where a tap lands in it.
  final _text = GlobalKey();

  /// The link a finger is down on: drawn pressed.
  TerminalLink? _pressed;

  /// The width of one character of the terminal's type.
  static double _cell(TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: 'M' * 20, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = p.width / 20;
    p.dispose();
    return w;
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final screen = ref.watch(screenProvider(widget.agentId));
    final scale = MediaQuery.textScalerOf(context);
    final palette = SbTermPalette.of(context);
    final style = SbTheme.mono(fontSize: _fontSize, height: _lineHeight / _fontSize, color: palette.fg);
    return LayoutBuilder(
      builder: (context, box) {
        final cell = scale.scale(_cell(style));
        final line = scale.scale(_lineHeight);
        // A column to spare: the type as drawn can be a hair wider than as measured, and a line one character too long
        // would wrap into two.
        final cols = ((box.maxWidth - _pad.horizontal) / cell).floor().clamp(21, 401) - 1;
        final rows = ((box.maxHeight - _pad.vertical) / line).floor().clamp(6, 200);
        WidgetsBinding.instance.addPostFrameCallback((_) => widget.onFit(cols, rows));
        final shown = terminalRows(screen, cols);
        final lines = [for (final r in shown) r.$1];
        final links = findRowLinks(lines, width: cols);
        final ranges = linkRanges(lines, links);
        final well = Color.alphaBlend(c.sunken, c.background);
        final loading = !screen.failed && (!screen.loaded || !widget.ready);
        final note = loading
            ? null
            : !screen.loaded
            ? l10n.screenFailed
            : (screen.lines.every((l) => l.trim().isEmpty) ? l10n.screenEmpty : null);
        return Container(
          key: const Key('lens-screen-well'),
          color: well,
          padding: _pad,
          child: loading
              ? Center(
                  key: const Key('terminal-loader'),
                  child: SbStageLoader(label: l10n.screenLoading),
                )
              : note != null
              ? Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(note, style: style.copyWith(color: c.textDim)),
                )
              : _Taps(
                  onTap: (at) {
                    final hit = linkAt(_text.currentContext, at, ranges);
                    if (hit != null) {
                      widget.onLink(hit);
                    } else {
                      widget.onTap();
                    }
                  },
                  child: SingleChildScrollView(
                    reverse: true, // the newest lines in view, at the bottom, as in a terminal
                    child: SelectionArea(
                      child: LinkGestures(
                        hit: (at) => linkAt(_text.currentContext, at, ranges),
                        onLongPress: widget.onHoldLink,
                        onPress: (link) {
                          if (link != _pressed && mounted) setState(() => _pressed = link);
                        },
                        child: SizedBox(
                          width: double.infinity,
                          // A terminal's lines, not wrapped once the PTY is this wide (one a hair too long is cut);
                          // wrapped while it is not (a box that cannot size it, the moment before it does), so nothing
                          // is lost.
                          child: KeyedSubtree(
                            key: _text,
                            child: Text.rich(
                              terminalSpan(
                                shown,
                                palette,
                                well,
                                links: links,
                                linkColor: palette.index(4),
                                pressed: _pressed,
                              ),
                              key: const Key('lens-screen-text'),
                              softWrap: shown.any((r) => r.$1.length > cols + 2),
                              overflow: TextOverflow.clip,
                              style: style,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

/// A tap that is not a scroll nor a long press (to select): [onTap], with where it landed. A Listener, out of the
/// gesture arena, so the selection and the scroll keep theirs.
class _Taps extends StatefulWidget {
  const _Taps({required this.onTap, required this.child});

  final ValueChanged<Offset> onTap;
  final Widget child;

  @override
  State<_Taps> createState() => _TapsState();
}

class _TapsState extends State<_Taps> {
  Offset? _down;
  DateTime? _at;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) {
      _down = e.position;
      _at = DateTime.now();
    },
    onPointerCancel: (_) => _down = null,
    onPointerUp: (e) {
      final down = _down;
      final at = _at;
      _down = null;
      if (down == null || at == null) return;
      if ((e.position - down).distance < 12 && DateTime.now().difference(at) < const Duration(milliseconds: 400)) {
        // After the gesture arena of this same event (the selection's tap takes its focus there), still within it:
        // a phone's browser opens its keyboard only for a focus a person's touch asked for.
        scheduleMicrotask(() => widget.onTap(e.position));
      }
    },
    child: widget.child,
  );
}

/// The screen as a terminal of [cols] shows it, each line with its runs: the lines as they are (the PTY is that wide once
/// the box sized it), the plain spaces at their ends and the blank lines at the end dropped, and a rule cut to the width
/// (one drawn for a wider window before the resize).
List<(String, List<TermRun>)> terminalRows(ScreenText screen, int cols) {
  final rule = RegExp(r'^[─━═╌┄┈╍┅┉\-_]{8,}$');
  final out = <(String, List<TermRun>)>[];
  for (var i = 0; i < screen.lines.length; i++) {
    final l = screen.lines[i];
    final runs = i < screen.styles.length ? screen.styles[i] : const <TermRun>[];
    if (l.length > cols && rule.hasMatch(l.trim())) {
      out.add((l.trim().substring(0, cols), const []));
      continue;
    }
    // A run with a background or reversed paints its spaces: those stay.
    final painted = runs.fold(
      0,
      (end, r) => r.bg != null || r.inverse ? (r.at + r.len > end ? r.at + r.len : end) : end,
    );
    final cps = l.runes.toList();
    var end = cps.length;
    while (end > painted && end > 0 && cps[end - 1] == 0x20) {
      end--;
    }
    out.add((end == cps.length ? l : String.fromCharCodes(cps, 0, end), runs));
  }
  while (out.isNotEmpty && out.last.$1.isEmpty && out.last.$2.isEmpty) {
    out.removeLast();
  }
  return out;
}

/// The rows as one text: each run in its colours ([palette]; reverse video on [well] when it has no background), and
/// the pieces of [links] underlined in [linkColor].
TextSpan terminalSpan(
  List<(String, List<TermRun>)> rows,
  SbTermPalette palette,
  Color well, {
  List<RowLink> links = const [],
  Color? linkColor,
  TerminalLink? pressed,
}) {
  Color color(TermColor c) => c.isRgb ? Color(0xFF000000 | c.value) : palette.index(c.value);
  TextStyle styleOf(TermRun r) {
    // Bold brightens the eight base colours, as the Studio's xterm draws it.
    final fgIndex = r.fg != null && !r.fg!.isRgb && r.bold && r.fg!.value < 8 ? TermColor.index(r.fg!.value + 8) : r.fg;
    var fg = fgIndex == null ? palette.fg : color(fgIndex);
    var bg = r.bg == null ? null : color(r.bg!);
    if (r.inverse) (fg, bg) = (bg ?? well, fg);
    return TextStyle(
      color: r.dim ? fg.withValues(alpha: 0.55) : fg,
      backgroundColor: bg,
      fontWeight: r.bold ? FontWeight.w700 : null,
      fontStyle: r.italic ? FontStyle.italic : null,
      decoration: r.underline ? TextDecoration.underline : null,
    );
  }

  final link = linkStyle(linkColor ?? palette.index(4));
  final down = linkStyle(linkColor ?? palette.index(4), pressed: true);
  final spans = <InlineSpan>[];
  for (var i = 0; i < rows.length; i++) {
    if (i > 0) spans.add(const TextSpan(text: '\n'));
    final (line, runs) = rows[i];
    final linked = runeRanges(line, links.where((l) => l.row == i));
    if (runs.isEmpty && linked.isEmpty) {
      spans.add(TextSpan(text: line));
      continue;
    }
    final cps = line.runes.toList();
    // A piece of the line, cut again where a link starts or ends.
    void add(int from, int to, TextStyle? style) {
      final cuts = {from, to};
      for (final (s, e, _) in linked) {
        if (s > from && s < to) cuts.add(s);
        if (e > from && e < to) cuts.add(e);
      }
      final points = cuts.toList()..sort();
      for (var k = 0; k + 1 < points.length; k++) {
        final (a, b) = (points[k], points[k + 1]);
        final on = linked.where((r) => r.$1 <= a && b <= r.$2).firstOrNull;
        final s = on == null ? style : (style ?? const TextStyle()).merge(on.$3 == pressed ? down : link);
        spans.add(TextSpan(text: String.fromCharCodes(cps, a, b), style: s));
      }
    }

    var at = 0;
    for (final r in runs) {
      final from = r.at.clamp(at, cps.length);
      final to = (r.at + r.len).clamp(from, cps.length);
      if (from > at) add(at, from, null);
      if (to > from) add(from, to, styleOf(r));
      at = to;
    }
    if (at < cps.length) add(at, cps.length, null);
  }
  return TextSpan(children: spans);
}

/// The field: `$` for a shell, `›` for an agent, and Send.
class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.canSend,
    required this.shell,
    required this.hint,
    required this.sendLabel,
    required this.speakLabel,
    required this.speakEnabled,
    required this.onSpeak,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;

  /// A line can go now (the field stays enabled when it cannot, to keep its focus).
  final bool canSend;
  final bool shell;
  final String hint;
  final String sendLabel;
  final ValueChanged<String> onSubmitted;
  final String speakLabel;
  final bool speakEnabled;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final tone = shell ? c.warning : c.accentBright;
    return Container(
      height: 48, // the mic's and Send's 48 px tap targets
      padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
      decoration: BoxDecoration(color: c.quiet, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Text(
              shell ? r'$' : '›',
              style: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w700, color: tone),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('shell-input'),
              controller: controller,
              focusNode: focusNode,
              enabled: enabled,
              keyboardType: TextInputType.text,
              keyboardAppearance: Brightness.dark,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.send,
              onSubmitted: onSubmitted,
              onEditingComplete: () {}, // Enter keeps the keyboard up
              cursorColor: tone,
              style: SbTheme.mono(fontSize: 12.5, color: c.text),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hint,
                hintMaxLines: 1,
                hintStyle: SbTheme.mono(fontSize: 12.5, color: c.textDim),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final can = canSend && controller.text.trim().isNotEmpty;
              // The field empty, the mic (the dock's capsule): speak to the sysop about this tab.
              if (controller.text.trim().isEmpty) {
                return IconButton(
                  key: const Key('terminal-speak'),
                  tooltip: speakLabel,
                  constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    backgroundColor: speakEnabled ? c.accentStrong : c.surfaceHover,
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  onPressed: onSpeak,
                  icon: SbIcon('mic', size: 16, color: speakEnabled ? c.onAccentStrong : c.textDim),
                );
              }
              return IconButton(
                key: const Key('shell-send'),
                tooltip: sendLabel,
                constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                padding: EdgeInsets.zero,
                onPressed: can ? () => onSubmitted(controller.text) : null,
                icon: SbIcon('send', size: 15, color: can ? tone : c.textDim),
              );
            },
          ),
        ],
      ),
    );
  }
}
