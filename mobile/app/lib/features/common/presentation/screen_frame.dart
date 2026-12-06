import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../router/routes.dart';
import '../../connection/application/connection_provider.dart';
import '../application/phone_clock.dart';
import 'back_to_sysop.dart';
import 'two_pane.dart';

/// The head of every screen opened from the sysop (design.css `.list-head`): Back, the title in mono 15/20 · 700, what
/// it holds in mono 11 after it, and an action on the right. 56 high, taller with larger text, never cut.
class ScreenHead extends StatelessWidget {
  const ScreenHead({super.key, required this.title, this.after = const [], this.trailing, this.titleKey});

  final String title;

  /// What follows the title on its line (`agy · tab 2`, `devbox · 2 busy`), each in its own style.
  final List<InlineSpan> after;
  final Widget? trailing;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: EdgeInsets.fromLTRB(4, 4, trailing == null ? 16 : 2, 4),
        child: Row(
          children: [
            const BackToSysop(),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title, // .name: mono 15/20 · 700
                      key: titleKey,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.mono(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w700, color: c.text),
                    ),
                  ),
                  if (after.isNotEmpty)
                    Text.rich(
                      TextSpan(
                        style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim), // .kind
                        children: after,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// A screen opened from the sysop: its head ([ScreenHead]) and its body, capped and centred on wide windows and kept
/// above the keyboard ([AdaptiveScaffold]).
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({super.key, required this.title, this.after = const [], this.child});

  final String title;
  final List<InlineSpan> after;
  final Widget? child;

  @override
  Widget build(BuildContext context) => AdaptiveScaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHead(title: title, after: after),
        Expanded(child: child ?? const SizedBox.shrink()),
      ],
    ),
  );
}

/// The loading slot of every screen: where it waits for the box (mobile plan M67): its skeleton, shimmering gently (still under reduced motion);
/// after [slowAfter] a line under it, "Taking longer than usual · Connection details" (Connection pushed); after
/// [retryAfter] a Retry at the bottom, in the thumb's reach, which counts afresh. A screen reader hears [label] (or
/// "Loading") once, never the empty blocks, and the slow line once when it comes.
class LoadingSlot extends ConsumerStatefulWidget {
  const LoadingSlot({super.key, required this.child, this.label, this.onRetry, this.showDetails = true});

  /// The skeleton: the shape of what is coming.
  final Widget child;

  /// What a screen reader hears; "Loading" when null.
  final String? label;

  /// Retry: what the screen does to read again; the link tries again now when null.
  final VoidCallback? onRetry;

  /// Whether the slow line links to Connection (not on Connection itself).
  final bool showDetails;

  static const slowAfter = Duration(seconds: 8);
  static const retryAfter = Duration(seconds: 30);

  @override
  ConsumerState<LoadingSlot> createState() => _LoadingSlotState();
}

enum _Wait { quiet, slow, retry }

class _LoadingSlotState extends ConsumerState<LoadingSlot> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(vsync: this, duration: _sweepPeriod);
  final _timers = <Timer>[];
  var _wait = _Wait.quiet;

  /// One pass of the shimmer and its rest before the next.
  static const _sweepPeriod = Duration(milliseconds: 1800);

  @override
  void initState() {
    super.initState();
    _count();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep
        ..stop()
        ..value = 0;
    } else if (!_sweep.isAnimating) {
      unawaited(_sweep.repeat());
    }
  }

  void _count() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers
      ..clear()
      ..add(Timer(LoadingSlot.slowAfter, () => _reach(_Wait.slow)))
      ..add(Timer(LoadingSlot.retryAfter, () => _reach(_Wait.retry)));
  }

  void _reach(_Wait next) {
    if (!mounted) return;
    setState(() => _wait = next);
    if (next == _Wait.slow) {
      final words = context.l10n.loadingSlow;
      unawaited(SemanticsService.sendAnnouncement(View.of(context), words, Directionality.of(context)));
    }
  }

  void _retry() {
    ref.read(hapticsProvider).light();
    setState(() => _wait = _Wait.quiet);
    _count();
    final retry = widget.onRetry;
    if (retry != null) {
      retry();
    } else {
      unawaited(ref.read(connectionActionsProvider).tryAgain());
    }
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final still = MediaQuery.disableAnimationsOf(context);
    final skeleton = Semantics(
      key: const Key('loading-slot'),
      container: true,
      label: widget.label ?? l10n.loadingLabel,
      child: ExcludeSemantics(
        child: still
            ? widget.child
            : AnimatedBuilder(
                animation: _sweep,
                child: widget.child,
                builder: (context, child) => ShaderMask(
                  blendMode: BlendMode.srcATop,
                  shaderCallback: (bounds) => _shimmer(c, _sweep.value).createShader(bounds),
                  child: child,
                ),
              ),
      ),
    );
    final Widget notice = _wait == _Wait.quiet
        ? const SizedBox(key: Key('loading-quiet'), width: double.infinity)
        : _SlowNotice(
            key: const Key('loading-slow'),
            retry: _wait == _Wait.retry,
            showDetails: widget.showDetails,
            onRetry: _retry,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: skeleton),
        if (still)
          notice
        else
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: AnimatedSwitcher(duration: const Duration(milliseconds: 260), child: notice),
          ),
      ],
    );
  }

  /// A soft band of light crossing the skeleton on a slant, then a rest (the last 40 % of the period, off screen).
  static Gradient _shimmer(SbColors c, double t) {
    final x = -1.6 + 3.2 * (t / 0.6).clamp(0.0, 1.0);
    final light = c.text.withValues(alpha: 0.05);
    final none = light.withValues(alpha: 0);
    return LinearGradient(
      begin: Alignment(x - 0.6, -0.3),
      end: Alignment(x + 0.6, 0.3),
      colors: [none, light, none],
      stops: const [0, 0.5, 1],
    );
  }
}

/// Under the skeleton once it is slow: what is happening, the way to Connection, and later Retry.
class _SlowNotice extends StatelessWidget {
  const _SlowNotice({super.key, required this.retry, required this.showDetails, required this.onRetry});

  final bool retry;
  final bool showDetails;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final style = SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: Text(l10n.loadingSlow, style: style, textAlign: TextAlign.center),
              ),
              if (showDetails) ...[
                ExcludeSemantics(child: Text('  ·  ', style: style)),
                TextButton(
                  key: const Key('loading-details'),
                  onPressed: () => openDetail(context, Routes.connection),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    foregroundColor: c.accent,
                    textStyle: SbTheme.sans(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600),
                  ),
                  child: Text(l10n.loadingDetails),
                ),
              ],
            ],
          ),
          if (retry)
            Center(
              child: ConstrainedBox(
                // A phone's width at most: on a tablet, a button, not a bar across the window.
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FilledButton.icon(
                    key: const Key('loading-retry'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    label: Text(l10n.loadingRetry),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The refresh slot of every list screen that is not live (mobile plan M79): the platform's pull to refresh around
/// [child] (`RefreshIndicator.adaptive`), a light haptic when the pull has finished, and the time of the last read for
/// the [RefreshStamp] at the end of the list. Live screens (home, the Lens) keep their own pull and no stamp.
class RefreshSlot extends ConsumerStatefulWidget {
  const RefreshSlot({super.key, required this.onRefresh, required Widget this.child, this.notificationPredicate})
    : builder = null;

  /// For a list that brings its own indicator (a sliver one under a large title): [builder] gets the pull to wire in.
  const RefreshSlot.custom({super.key, required this.onRefresh, required this.builder})
    : child = null,
      notificationPredicate = null;

  /// What the screen does to read again.
  final Future<void> Function() onRefresh;
  final Widget? child;
  final ScrollNotificationPredicate? notificationPredicate;
  final Widget Function(BuildContext context, Future<void> Function() refresh)? builder;

  @override
  ConsumerState<RefreshSlot> createState() => _RefreshSlotState();
}

class _RefreshSlotState extends ConsumerState<RefreshSlot> {
  /// When what the list shows was read: the slot's first showing, then each finished pull.
  late var _at = _now();

  DateTime _now() => ref.read(localNowProvider)();

  Future<void> _refresh() async {
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        ref.read(hapticsProvider).light();
        setState(() => _at = _now());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final builder = widget.builder;
    final Widget body = builder != null
        ? builder(context, _refresh)
        : RefreshIndicator.adaptive(
            key: const Key('refresh-slot'),
            color: SbColors.of(context).accent,
            notificationPredicate: widget.notificationPredicate ?? defaultScrollNotificationPredicate,
            onRefresh: _refresh,
            child: widget.child!,
          );
    return _RefreshedAt(at: _at, child: body);
  }
}

class _RefreshedAt extends InheritedWidget {
  const _RefreshedAt({required this.at, required super.child});

  final DateTime at;

  @override
  bool updateShouldNotify(_RefreshedAt old) => old.at != at;
}

/// The quiet line at the end of a list in a [RefreshSlot]: "Updated 05:49". Nothing outside a slot (a live screen).
class RefreshStamp extends StatelessWidget {
  const RefreshStamp({super.key});

  @override
  Widget build(BuildContext context) {
    final at = context.dependOnInheritedWidgetOfExactType<_RefreshedAt>()?.at;
    if (at == null) return const SizedBox.shrink();
    final c = SbColors.of(context);
    return Padding(
      key: const Key('refresh-stamp'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        context.l10n.refreshUpdated(at),
        textAlign: TextAlign.center,
        // Muted, not dim: thin 12 px glyphs in the dim tone measure under 4.5:1 once anti-aliased (M24).
        style: SbTheme.sans(fontSize: 12, height: 16 / 12, color: c.textMuted),
      ),
    );
  }
}
