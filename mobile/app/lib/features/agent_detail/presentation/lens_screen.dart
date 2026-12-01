import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agents/domain/agent_card.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/command_words.dart';
import '../../sysop/presentation/sysop_dock.dart';
import '../application/lens_provider.dart';
import '../domain/lens.dart';
import 'lens_sections.dart';

/// Agent screen (or dedicated Basic Shell screen when `lens.card.isShell`):
///
/// - For an **Agent**: compact header with sprite well, worktree branch and `>_` button (opens the Agent Terminal
///   drawer), top [SbStatusStrip], chronological Sysop reading + steps, blocked permission dialog when waiting,
///   clickable live Agent Terminal preview card, and a single dock with `SYSOP | DIRECT` switch.
/// - For a **Shell**: dedicated basic shell view with live Mocha terminal, quick key strip (`Tab`, `↑`, `↓`, `Enter`,
///   `Esc`, `|`, `~`, `/`), `Ctrl+C` in header, and direct `$ Run in shell…` input.
class LensScreen extends ConsumerStatefulWidget {
  const LensScreen({super.key, required this.agentId});

  final String agentId;

  @override
  ConsumerState<LensScreen> createState() => _LensScreenState();
}

class _LensScreenState extends ConsumerState<LensScreen> {
  bool _directMode = false;

  @override
  Widget build(BuildContext context) {
    final lens = ref.watch(lensProvider(widget.agentId));
    final c = SbColors.of(context);
    final l10n = context.l10n;

    if (lens == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AgentHeader(lens: null, agentId: widget.agentId),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  l10n.tabClosed,
                  style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (lens.card.isShell) {
      return _BasicShellView(lens: lens);
    }

    final card = lens.card;
    final blocked = card.status == AgentStatus.blocked;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AgentHeader(
              lens: lens,
              agentId: widget.agentId,
              onOpenTerminal: () => _showAgentTerminalSheet(context, lens),
            ),
            _AgentStatusStrip(lens: lens),
            Expanded(
              child: ListView(
                key: const Key('lens-body'),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                children: [
                  Center(
                    child: Text(
                      l10n.todayLabel,
                      style: SbTheme.mono(fontSize: 10, color: c.textDim).copyWith(letterSpacing: 0.9),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LensSummary(lens: lens),
                  if (lens.steps.isNotEmpty) ...[const SizedBox(height: 14), _SysopStepsTimeline(lens: lens)],
                  if (blocked) ...[const SizedBox(height: 14), LensDialog(card: card)],
                  const SizedBox(height: 14),
                  _AgentTerminalPreview(agentId: widget.agentId, onOpen: () => _showAgentTerminalSheet(context, lens)),
                ],
              ),
            ),
            SysopDock(
              placeholder: _directMode ? l10n.typeIntoTerminal(card.title) : l10n.tellSysopAbout(card.title),
              agentHint: widget.agentId,
              directStyle: _directMode,
              topBanner: _directMode
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                      child: Text(
                        l10n.directModeWarn(card.title.toUpperCase()),
                        style: SbTheme.mono(fontSize: 10, fontWeight: FontWeight.w600, color: c.warning),
                      ),
                    )
                  : null,
              leading: _ModeToggle(direct: _directMode, onChanged: (v) => setState(() => _directMode = v)),
              onSendOverride: _directMode
                  ? (text) => ref.read(sysopCommandsProvider).send(widget.agentId, input: false, text: text)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _AgentHeader extends StatelessWidget {
  const _AgentHeader({required this.lens, required this.agentId, this.onOpenTerminal});

  final Lens? lens;
  final String agentId;
  final VoidCallback? onOpenTerminal;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final card = lens?.card;
    final hasBranch = card?.branch != null;
    final sub = lens == null
        ? null
        : (hasBranch
              ? (lens!.base != null ? l10n.branchToBase(card!.branch!, lens!.base!) : card!.branch!)
              : lens!.cwd);

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 10, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.separator)),
      ),
      child: Row(
        children: [
          const BackToSysop(),
          if (card != null) ...[SbSpriteWell(sprite: card.sprite, size: 30, spriteSize: 16), const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  card?.title ?? agentId,
                  key: const Key('lens-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.sans(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.text),
                ),
                if (sub != null)
                  Row(
                    children: [
                      if (hasBranch && lens!.base != null) ...[
                        SbIcon('branch-sm', size: 11, color: c.textDim),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (onOpenTerminal != null)
            IconButton(
              key: const Key('open-agent-terminal'),
              tooltip: l10n.openTerminal,
              constraints: const BoxConstraints.tightFor(width: 38, height: 38),
              padding: EdgeInsets.zero,
              onPressed: onOpenTerminal,
              icon: Text(
                '>_',
                style: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w700, color: c.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

class _AgentStatusStrip extends ConsumerWidget {
  const _AgentStatusStrip({required this.lens});

  final Lens lens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final card = lens.card;
    final elapsed = ref.watch(elapsedProvider(lens.stateSince));
    final dur = elapsed == null ? null : _duration(context, elapsed);

    return switch (card.status) {
      AgentStatus.working => SbStatusStrip(
        key: const Key('lens-state'),
        label: l10n.lensState(card.status.name),
        tone: c.accentBright,
        progress: card.progress,
        progressColor: SbSpriteWell.accentOf(card.sprite),
        trailing: card.progress != null ? '${card.progress}%' : dur,
      ),
      AgentStatus.blocked => SbStatusStrip(
        key: const Key('lens-state'),
        label: l10n.lensState(card.status.name),
        tone: c.warning,
        dot: SbDot.blocked,
        highlighted: true,
        trailing: card.message ?? card.blockedKind ?? dur,
      ),
      AgentStatus.done => SbStatusStrip(
        key: const Key('lens-state'),
        label: '✓ ${l10n.lensState(card.status.name)}',
        tone: c.success,
        trailing: dur,
      ),
      AgentStatus.error => SbStatusStrip(
        key: const Key('lens-state'),
        label: l10n.lensState(card.status.name),
        tone: c.danger,
        dot: SbDot.error,
        trailing: dur,
      ),
      AgentStatus.idle || AgentStatus.unknown => SbStatusStrip(
        key: const Key('lens-state'),
        label: l10n.lensState(card.status.name),
        tone: c.textDim,
        trailing: lens.cwd,
      ),
    };
  }
}

class _SysopStepsTimeline extends StatelessWidget {
  const _SysopStepsTimeline({required this.lens});

  final Lens lens;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.separator),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.lensSysopHereToday(lens.stepsToday),
            style: SbTheme.mono(fontSize: 10, color: c.textDim).copyWith(letterSpacing: 0.7),
          ),
          const SizedBox(height: 8),
          for (final (i, step) in lens.steps.indexed) ...[
            if (i > 0) const SizedBox(height: 5),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.done ? '✓' : '●',
                  style: SbTheme.mono(fontSize: 11, color: step.done ? c.success : c.attention),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    step.label,
                    style: SbTheme.mono(fontSize: 11.5, height: 16 / 11.5, color: c.textMuted),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  DateFormat.Hm(locale).format(step.at.toLocal()),
                  style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Clickable compact live preview of the agent's terminal inside the Agent screen.
class _AgentTerminalPreview extends StatelessWidget {
  const _AgentTerminalPreview({required this.agentId, required this.onOpen});

  final String agentId;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return InkWell(
      key: const Key('agent-terminal-preview'),
      borderRadius: BorderRadius.circular(14),
      onTap: onOpen,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.separatorStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: c.surfaceRaised,
              child: Row(
                children: [
                  Expanded(
                    child: Text(l10n.agentTerminalLabel, style: SbTheme.mono(fontSize: 10.5, color: c.textDim)),
                  ),
                  Text(
                    l10n.openTerminal,
                    style: SbTheme.sans(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.accent),
                  ),
                ],
              ),
            ),
            IgnorePointer(child: LensScreenText(agentId: agentId, height: 140, showHeader: false)),
          ],
        ),
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.direct, required this.onChanged});

  final bool direct;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeChip(
            key: const Key('mode-sysop'),
            label: l10n.modeSysop,
            active: !direct,
            bg: c.accentStrong,
            fg: c.onAccentStrong,
            onTap: () => onChanged(false),
          ),
          _ModeChip(
            key: const Key('mode-direct'),
            label: l10n.modeDirect,
            active: direct,
            bg: c.warning,
            fg: c.background,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    super.key,
    required this.label,
    required this.active,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(color: active ? bg : const Color(0x00000000), borderRadius: BorderRadius.circular(9)),
        child: Text(
          label,
          style: SbTheme.mono(fontSize: 10, fontWeight: FontWeight.w700, color: active ? fg : c.textDim),
        ),
      ),
    );
  }
}

/// Bottom sheet drawer for an agent's full live terminal + 2-row key grid.
Future<void> _showAgentTerminalSheet(BuildContext context, Lens lens) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: SbColors.of(context).surface,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (_) => _AgentTerminalDrawer(lens: lens),
);

class _AgentTerminalDrawer extends ConsumerWidget {
  const _AgentTerminalDrawer({required this.lens});

  final Lens lens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final unable = ref.watch(unableProvider);
    final screenH = (MediaQuery.sizeOf(context).height * 0.42).clamp(220.0, 380.0);

    return SafeArea(
      key: const Key('agent-terminal-drawer'),
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: c.textDim.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.agentTerminalTitle(lens.card.title),
                          style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w700, color: c.text),
                        ),
                        Text(
                          lens.cwd,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: SbIcon('x', size: 16, color: c.textMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: c.separator),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: LensScreenText(agentId: lens.card.agentId, height: screenH, showHeader: false),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
              child: LensKeyGrid(
                keyPrefix: 'drawer-key-',
                onKey: unable == null
                    ? (keys) =>
                          unawaited(ref.read(sysopCommandsProvider).send(lens.card.agentId, input: true, text: keys))
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dedicated Basic Shell screen when `lens.card.isShell` is true.
class _BasicShellView extends ConsumerStatefulWidget {
  const _BasicShellView({required this.lens});

  final Lens lens;

  @override
  ConsumerState<_BasicShellView> createState() => _BasicShellViewState();
}

class _BasicShellViewState extends ConsumerState<_BasicShellView> {
  final _cmd = TextEditingController();
  final _cmdFocus = FocusNode();
  int _pending = 0;
  String? _error;

  static const _quickKeys = [
    ('Tab', '{Tab}'),
    ('↑', '{Up}'),
    ('↓', '{Down}'),
    ('Enter', '{Enter}'),
    ('Esc', '{Esc}'),
    ('|', '|'),
    ('~', '~'),
    ('/', '/'),
  ];

  @override
  void dispose() {
    _cmd.dispose();
    _cmdFocus.dispose();
    super.dispose();
  }

  /// The commands typed and not yet confirmed by the box (~3 s each), sent one after the other.
  Future<void> _queue = Future.value();

  /// A command typed in the field: it leaves the field at once, so the next one can be typed (and sent: it waits its
  /// turn, never dropped) while the box confirms this one; it comes back if it was not sent.
  Future<void> _run(String text) {
    if (text.isEmpty) return Future.value();
    _cmd.clear();
    setState(() {
      _pending++;
      _error = null;
    });
    return _queue = _queue.then((_) async {
      try {
        await ref.read(sysopCommandsProvider).send(widget.lens.card.agentId, input: false, text: text);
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

  /// A key (Ctrl+C, Esc, the arrows...): never waits for a command still being confirmed, as in a terminal.
  Future<void> _key(String keys) async {
    setState(() => _error = null);
    try {
      await ref.read(sysopCommandsProvider).send(widget.lens.card.agentId, input: true, text: keys);
    } on CommandFailure catch (f) {
      if (mounted) setState(() => _error = context.failureWords(f.kind));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final unable = ref.watch(unableProvider);
    final canSend = unable == null;

    return Scaffold(
      key: const Key('basic-shell-view'),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(6, 4, 12, 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.separator)),
              ),
              child: Row(
                children: [
                  const BackToSysop(),
                  const SbSpriteWell(sprite: 'shell', size: 30, spriteSize: 16),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.lens.card.title,
                          key: const Key('lens-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.sans(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.text),
                        ),
                        Text(
                          '${l10n.shellLabel} · ${widget.lens.cwd}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.mono(fontSize: 10.5, color: c.textDim),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: const Key('shell-ctrl-c'),
                    onPressed: canSend ? () => _key('{C-c}') : null,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      backgroundColor: c.dangerBg,
                      foregroundColor: c.danger,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text('Ctrl+C', style: SbTheme.mono(fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            // Live only while the box can be reached; otherwise why nothing can be typed (offline, read-only...).
            SbStatusStrip(
              key: const Key('shell-strip'),
              label: unable == null ? l10n.basicShellLive : context.unableWords(unable),
              tone: unable == null ? c.textMuted : c.warning,
              dot: unable == null ? SbDot.done : SbDot.idle,
              trailing: unable == null ? widget.lens.card.message : null,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: LayoutBuilder(
                  builder: (_, box) =>
                      LensScreenText(agentId: widget.lens.card.agentId, height: box.maxHeight, showHeader: false),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Row(
                children: [
                  for (final (i, (label, seq)) in _quickKeys.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    InkWell(
                      key: Key('shell-key-${label.toLowerCase()}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: canSend ? () => _key(seq) : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.surfaceRaised,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: c.separatorStrong),
                        ),
                        child: Text(
                          label,
                          style: SbTheme.mono(fontSize: 11, fontWeight: FontWeight.w600, color: c.text),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_error != null || _pending > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Text(
                  _error ?? l10n.sending,
                  key: const Key('shell-line'),
                  style: SbTheme.mono(fontSize: 11, color: _error != null ? c.danger : c.textDim),
                ),
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
              decoration: BoxDecoration(
                color: c.background,
                border: Border(top: BorderSide(color: c.separator)),
              ),
              child: Container(
                height: 44,
                padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
                decoration: BoxDecoration(
                  color: c.warning.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: c.warning.withValues(alpha: 0.42)),
                ),
                child: Row(
                  children: [
                    Text(
                      r'$',
                      style: SbTheme.mono(fontSize: 13, fontWeight: FontWeight.w700, color: c.warning),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('shell-input'),
                        controller: _cmd,
                        enabled: canSend,
                        textInputAction: TextInputAction.send,
                        focusNode: _cmdFocus,
                        onSubmitted: (v) {
                          unawaited(_run(v.trim()));
                          // The focus (and the phone's keyboard) back in the field, for the next command.
                          _cmdFocus.requestFocus();
                        },
                        style: SbTheme.mono(fontSize: 12.5, color: c.text),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: l10n.basicShellPrompt,
                          hintStyle: SbTheme.mono(fontSize: 12.5, color: c.textDim),
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(backgroundColor: c.warning, foregroundColor: c.background),
                      onPressed: canSend ? () => _run(_cmd.text.trim()) : null,
                      icon: SbIcon('send', size: 15, color: c.background),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _duration(BuildContext context, Duration d) {
  final l10n = context.l10n;
  if (d.inHours > 0) return l10n.durationHours(d.inHours, d.inMinutes % 60);
  if (d.inMinutes > 0) return l10n.durationMinutes(d.inMinutes, d.inSeconds % 60);
  return l10n.durationSeconds(d.inSeconds);
}
