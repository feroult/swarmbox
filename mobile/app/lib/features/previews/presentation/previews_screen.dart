import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/application/stale_provider.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../common/presentation/stale_banner.dart';
import '../application/previews_provider.dart';
import '../domain/preview_rows.dart';
import 'preview_sheet.dart';
import 'preview_words.dart';
import 'swipe_row.dart';

/// Previews: the box's dev servers as a native list in two sections, Shared and Detected, each row with its state (an
/// icon and a word) and its latency. A tap opens a shared one in the browser view inside the app; swiping a row gives
/// Share and Copy; a long press gives its action sheet. Pull to refresh; read again every 10 s while it is in front.
class PreviewsScreen extends ConsumerStatefulWidget {
  const PreviewsScreen({super.key});

  @override
  ConsumerState<PreviewsScreen> createState() => _PreviewsScreenState();
}

class _PreviewsScreenState extends ConsumerState<PreviewsScreen> {
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // In front only while the app is: no reads from the background.
    _life = AppLifecycleListener(
      onShow: () => ref.read(previewsProvider.notifier).visible(true),
      onHide: () => ref.read(previewsProvider.notifier).visible(false),
    );
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(previewsProvider);
    // A server that came up while the list is seen: a light haptic as it slides in.
    ref.listen(previewsProvider.select((s) => s.fresh), (_, fresh) {
      if (fresh.isNotEmpty) unawaited(HapticFeedback.lightImpact());
    });
    final sections = state.sections;
    final up = sections?.shared.where((r) => r.alive).length;
    // Lost, the count is the box's last word: said at when (M59).
    final staleAt = ref.watch(staleProvider)?.lastLive;
    return ScreenFrame(
      title: l10n.previewsTitle,
      after: [
        if (up != null && !sections!.isEmpty)
          TextSpan(text: staleAt == null ? l10n.previewsCount(up) : l10n.stalePreviewsCount(up, staleAt)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const StaleBanner(),
          Expanded(child: _body(state)),
        ],
      ),
    );
  }

  Widget _body(PreviewsState state) {
    final l10n = context.l10n;
    return switch (state) {
      PreviewsState(unsupported: true) => _Message(icon: Icons.update_rounded, text: l10n.previewsUnsupported),
      PreviewsState(loading: true) => LoadingSlot(
        onRetry: () => unawaited(ref.read(previewsProvider.notifier).refresh()),
        child: const _Skeleton(),
      ),
      _ => RefreshIndicator.adaptive(
        key: const Key('previews-refresh'),
        onRefresh: () async {
          unawaited(HapticFeedback.mediumImpact());
          await ref.read(previewsProvider.notifier).refresh();
        },
        child: _List(state: state),
      ),
    };
  }
}

class _List extends ConsumerWidget {
  const _List({required this.state});

  final PreviewsState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sections = state.sections ?? const PreviewSections();
    final hasManageCap = ref.watch(previewsHasManageCapabilityProvider);
    final manageUnable = ref.watch(previewsManageUnableProvider);
    final canManage = manageUnable == null;
    final down = sections.downShared;
    // Lost: the rows are dimmed and say no latency, the banner above says why nothing can be changed (M59).
    final stale = ref.watch(staleProvider) != null;
    Widget dim(Widget child) => stale ? Opacity(key: const Key('previews-stale'), opacity: 0.62, child: child) : child;
    return ListView(
      key: const Key('previews'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32), // the frame keeps it a readable column on a tablet
      children: [
        if (state.failed) _Failed(l10n.previewsFailed),
        if (sections.isEmpty)
          const _Empty()
        else ...[
          if (sections.shared.isNotEmpty) ...[
            SetHead(l10n.previewsShared, first: !state.failed),
            dim(
              SetGroup(
                children: [
                  for (final r in sections.shared)
                    _Row(r, arriving: state.fresh.contains(r.port), canManage: canManage, stale: stale),
                ],
              ),
            ),
            if (hasManageCap && down.isNotEmpty)
              _PruneFooter(
                down: down,
                enabled: canManage,
                unable: stale ? null : manageUnableWords(context, manageUnable),
              ),
          ],
          if (sections.detected.isNotEmpty) ...[
            SetHead(l10n.previewsDetected, first: !state.failed && sections.shared.isEmpty),
            dim(
              SetGroup(
                children: [
                  for (final r in sections.detected)
                    _Row(r, arriving: state.fresh.contains(r.port), canManage: canManage, stale: stale),
                ],
              ),
            ),
            _Note(hasManageCap ? l10n.previewsDetectedNoteManage : l10n.previewsDetectedNote),
          ],
        ],
      ],
    );
  }
}

/// Section footer under Shared when one or more shared previews are down: opens the prune confirm.
class _PruneFooter extends StatelessWidget {
  const _PruneFooter({required this.down, required this.enabled, this.unable});

  final List<PreviewRow> down;
  final bool enabled;
  final String? unable;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            key: const Key('previews-prune'),
            onPressed: enabled ? () => unawaited(pruneDownPreviews(context, down)) : null,
            style: TextButton.styleFrom(
              foregroundColor: c.danger,
              disabledForegroundColor: c.textDim,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            icon: const Icon(Icons.delete_sweep_rounded, size: 18),
            label: Text(
              l10n.previewsRemoveDownButton(down.length),
              style: SbTheme.sans(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500),
            ),
          ),
          if (unable != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
              child: Text(
                unable!,
                style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
              ),
            ),
        ],
      ),
    );
  }
}

/// One dev server: its state's icon, its name and port, then its state's word and latency, then where it runs.
class _Row extends StatelessWidget {
  _Row(this.row, {required this.arriving, required this.canManage, this.stale = false})
    : super(key: ValueKey('preview-${row.port}'));

  final PreviewRow row;
  final bool arriving;
  final bool canManage;

  /// The box is lost: its last latency is no news, so it is not shown.
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final color = previewStateColor(c, row.health);
    final word = previewStateWord(context, row.health);
    final where = [?row.repoName, ?row.branch, if (row.isWorktree) l10n.previewsWorktree].join(' · ');
    final link = row.link;
    final leading = <SwipeAction>[
      if (!row.shared && canManage)
        SwipeAction(
          key: Key('preview-${row.port}-share-server'),
          label: l10n.previewsShare,
          semanticLabel: l10n.previewsShareServer,
          icon: Icons.public_rounded,
          color: c.accent,
          onTap: (ctx) => unawaited(shareDetectedPreview(ctx, row, haptic: false)),
        ),
    ];
    final trailing = <SwipeAction>[
      if (row.shared) ...[
        if (link != null) ...[
          SwipeAction(
            key: Key('preview-${row.port}-share'),
            label: l10n.previewsShare,
            icon: shareIcon(context),
            onTap: (ctx) => sharePreviewText(ctx, link, anchor: anchorOf(ctx)),
          ),
          SwipeAction(
            key: Key('preview-${row.port}-copy'),
            label: l10n.previewsCopy,
            semanticLabel: l10n.previewsCopyLink,
            icon: Icons.content_copy_rounded,
            color: c.textMuted,
            onTap: (ctx) => unawaited(copyPreviewText(ctx, link)),
          ),
        ],
        if (canManage)
          SwipeAction(
            key: Key('preview-${row.port}-stop'),
            label: l10n.previewsStopSharing,
            icon: Icons.link_off_rounded,
            color: c.danger,
            onTap: (ctx) => unawaited(stopSharingPreview(ctx, row)),
          ),
      ] else
        SwipeAction(
          key: Key('preview-${row.port}-copy-command'),
          label: l10n.previewsCopy,
          semanticLabel: l10n.previewsCopyCommand,
          icon: Icons.content_copy_rounded,
          color: c.textMuted,
          onTap: (ctx) => unawaited(copyPreviewText(ctx, row.shareCommand)),
        ),
    ];
    // One node for a screen reader: the row's words, a tap (open) and a long press (the sheet).
    final tile = MergeSemantics(
      child: InkWell(
        key: Key('preview-${row.port}-row'),
        onTap: () => unawaited(tapPreview(context, row)),
        onLongPress: () {
          unawaited(HapticFeedback.mediumImpact());
          unawaited(showPreviewSheet(context, row));
        },
        child: Semantics(
          button: true,
          label: l10n.previewsRowLabel(previewName(row), row.port, word),
          value: [
            if (row.latencyMs != null && !stale) l10n.previewsLatency(row.latencyMs!),
            if (where.isNotEmpty) where,
          ].join(', '),
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(previewStateIcon(row.health), size: 20, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: previewName(row), // sans 15/20 · 500
                                style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w500),
                              ),
                              TextSpan(
                                text: '  :${row.port}',
                                style: SbTheme.mono(fontSize: 12, height: 20 / 12, color: c.textDim),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.text),
                        ),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: word,
                                style: SbTheme.sans(
                                  fontSize: 13,
                                  height: 18 / 13,
                                  fontWeight: FontWeight.w600,
                                  color: color,
                                ),
                              ),
                              if (row.latencyMs != null && row.health != PreviewHealth.down && !stale)
                                TextSpan(
                                  text: ' · ${l10n.previewsLatency(row.latencyMs!)}',
                                  style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (where.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              where,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (row.openUrl != null) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.arrow_outward_rounded, size: 18, color: c.textDim),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return _Arrive(
      arriving: arriving,
      child: SwipeRow(
        leading: leading,
        trailing: trailing,
        fullSwipeLeading: leading.isNotEmpty,
        fullSwipeTrailing: row.shared && canManage,
        child: tile,
      ),
    );
  }
}

/// A row that came up while the list is seen slides in from the end and opens its space; at once under reduced motion.
class _Arrive extends StatefulWidget {
  const _Arrive({required this.arriving, required this.child});

  final bool arriving;
  final Widget child;

  @override
  State<_Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<_Arrive> with SingleTickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), value: 1);

  @override
  void initState() {
    super.initState();
    if (widget.arriving) _play();
  }

  @override
  void didUpdateWidget(_Arrive old) {
    super.didUpdateWidget(old);
    if (widget.arriving && !old.arriving) _play();
  }

  void _play() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
      _in.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _in, curve: Curves.easeOutCubic);
    return SizeTransition(
      sizeFactor: curve,
      alignment: AlignmentDirectional.topStart,
      child: SlideTransition(
        position: Tween(begin: const Offset(0.3, 0), end: Offset.zero).animate(curve),
        child: FadeTransition(opacity: curve, child: widget.child),
      ),
    );
  }
}

/// No dev server: a drawn browser window, one sentence about `swarmbox-preview <port>`, and Copy command.
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final command = l10n.previewsEmptyCommand;
    return Padding(
      key: const Key('previews-empty'),
      padding: const EdgeInsets.fromLTRB(32, 56, 32, 24),
      child: Column(
        children: [
          const ExcludeSemantics(child: _Window()),
          const SizedBox(height: 24),
          Text(
            l10n.previewsEmptyTitle,
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              l10n.previewsEmptyLine,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(10)),
            child: SelectableText(
              command,
              style: SbTheme.mono(fontSize: 13, height: 18 / 13, color: c.text),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('previews-copy-command'),
            style: FilledButton.styleFrom(
              backgroundColor: c.accentStrong,
              foregroundColor: c.onAccentStrong,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20),
            ),
            onPressed: () => unawaited(copyPreviewText(context, command)),
            icon: const Icon(Icons.content_copy_rounded, size: 18),
            label: Text(l10n.previewsCopyCommand),
          ),
        ],
      ),
    );
  }
}

/// The empty state's picture: a small browser window with a port where its page would be.
class _Window extends StatelessWidget {
  const _Window();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget dot(Color color) => Container(
      width: 8,
      height: 8,
      margin: const EdgeInsets.only(right: 5),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return Container(
      width: 168,
      height: 116,
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.separatorStrong),
      ),
      child: Column(
        children: [
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.separator)),
            ),
            child: Row(children: [dot(c.danger), dot(c.warning), dot(c.success)]),
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(child: Icon(Icons.public_rounded, size: 44, color: c.accent.withValues(alpha: 0.85))),
                Positioned(
                  right: 12,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      ':5173',
                      style: SbTheme.mono(fontSize: 11, height: 14 / 11, color: c.accentBright),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Before the first answer: three rows in the list's shape, quiet.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: c.quiet, borderRadius: BorderRadius.circular(4)),
    );
    return ListView(
      key: const Key('previews-loading'),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 8),
        SetGroup(
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: c.quiet, borderRadius: BorderRadius.circular(10)),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [bar(140 - i * 20.0, 12), const SizedBox(height: 8), bar(80, 10)],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A line over the list when the last read failed: the rows of the read before stay.
class _Failed extends StatelessWidget {
  const _Failed(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      key: const Key('previews-failed'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: c.attentionBg, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Icon(Icons.wifi_off_rounded, size: 18, color: c.attention),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The whole screen says one thing (the box does not serve previews).
class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: c.textDim),
            const SizedBox(height: 12),
            Text(
              text,
              key: const Key('previews-unsupported'),
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// A line under a group: what it means, mono 11/16, dim, on the row's text start.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(30, 8, 30, 0),
    child: Text(
      text,
      style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: SbColors.of(context).textDim),
    ),
  );
}
