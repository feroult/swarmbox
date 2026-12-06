import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../../router/routes.dart';
import '../../common/application/link_actions.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../common/presentation/step_up_sheet.dart';
import '../application/connection_provider.dart';
import '../domain/connection_info.dart';

/// The link to the box: its state, large and in words; what to do about it as the phone's own rows (Reconnect now,
/// Pair again and Forget this box, each destructive one asked first; Connect your own box in the demo); and the facts a
/// bug report needs behind "Technical details", which a long press copies. Opened from the Box hub or Settings.
class ConnectionScreen extends ConsumerWidget {
  const ConnectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final info = ref.watch(connectionInfoProvider);
    return ScreenFrame(
      title: l10n.connectionTitle,
      // Before the app knows its box (the paired boxes still being read): waiting, said so, with Retry (M67).
      child: info == null
          ? ref.watch(connectionSettledProvider)
                ? const SizedBox.shrink()
                : LoadingSlot(showDetails: false, onRetry: ref.read(pairedBoxesRetryProvider), child: const _Skeleton())
          : RefreshSlot(
              onRefresh: ref.read(connectionActionsProvider).tryAgain,
              child: ListView(
                key: const Key('connection-list'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _State(info: info),
                  _Actions(info: info),
                  _Details(info: info),
                  const RefreshStamp(),
                ],
              ),
            ),
    );
  }
}

/// Before the app knows its box: the state's shape (its mark and two lines), quiet.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
    child: Column(
      children: [
        SbSkeleton.circle(size: 72),
        SizedBox(height: 16),
        SbSkeleton(width: 150, height: 24),
        SizedBox(height: 12),
        SbSkeleton(width: 250, height: 13),
        SizedBox(height: 8),
        SbSkeleton(width: 180, height: 13),
      ],
    ),
  );
}

/// The state, large: a round mark in its colour, the word, and the sentence that says what it means.
class _State extends StatelessWidget {
  const _State({required this.info});

  final ConnectionInfo info;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final (word, icon, color) = switch (info.health) {
      ConnectionHealth.live => (l10n.connectionLive, Icons.cloud_done_outlined, c.success),
      ConnectionHealth.connecting => (l10n.connectionConnecting, Icons.cloud_sync_outlined, c.accent),
      ConnectionHealth.reconnecting => (l10n.connectionReconnecting, Icons.cloud_sync_outlined, c.warning),
      ConnectionHealth.needsLogin => (l10n.connectionNeedsLogin, Icons.lock_outline_rounded, c.danger),
      ConnectionHealth.incompatible => (l10n.connectionIncompatible, Icons.cloud_off_outlined, c.danger),
    };
    final line = switch ((info.source, info.health)) {
      (ConnectionSource.demo, _) => l10n.connectionDemoLine,
      (ConnectionSource.studio, ConnectionHealth.live) => l10n.connectionStudioLine,
      (_, ConnectionHealth.live) => l10n.connectionLiveLine(info.boxName),
      (_, ConnectionHealth.connecting) => l10n.connectionConnectingLine(info.boxName),
      (_, ConnectionHealth.reconnecting) => l10n.connectionReconnectingLine(
        info.boxName,
        (info.retryIn ?? Duration.zero).inSeconds,
      ),
      (_, ConnectionHealth.needsLogin) when info.canSignIn => l10n.connectionSignInLine(info.boxName),
      (_, ConnectionHealth.needsLogin) => l10n.connectionNeedsLoginLine(info.boxName),
      (_, ConnectionHealth.incompatible) => l10n.connectionIncompatibleLine(info.boxName),
    };
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: Column(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
                child: Icon(icon, size: 34, color: color),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              word, // the state, large: sans 26/32 · 700
              key: const Key('connection-state'),
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 26, height: 32 / 26, fontWeight: FontWeight.w700, color: color),
            ),
            const SizedBox(height: 6),
            Text(
              line,
              textAlign: TextAlign.center,
              style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// What can be done, as rows: Sign in or Reconnect now when the link is not live, Pair again, Forget this box (in red,
/// in a group of its own); in the demo, Connect your own box.
class _Actions extends ConsumerWidget {
  const _Actions({required this.info});

  final ConnectionInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final actions = ref.read(connectionActionsProvider);
    Widget icon(IconData data, Color color) => Icon(data, size: 22, color: color);

    switch (info.source) {
      case ConnectionSource.demo:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            SetGroup(
              children: [
                SetRow(
                  key: const Key('connection-own-box'),
                  label: l10n.connectionDemoConnect,
                  labelColor: c.accent,
                  leading: icon(Icons.add_link_rounded, c.accent),
                  onTap: () => context.push(Routes.connect),
                ),
              ],
            ),
          ],
        );
      case ConnectionSource.studio:
        return const SizedBox(height: 8);
      case ConnectionSource.paired:
        break;
    }
    final down = info.health != ConnectionHealth.live;
    final signIn = info.health == ConnectionHealth.needsLogin && info.canSignIn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        SetGroup(
          children: [
            if (signIn)
              SetRow(
                key: const Key('connection-sign-in'),
                label: l10n.connectionSignIn,
                labelColor: c.accent,
                leading: icon(Icons.login_rounded, c.accent),
                onTap: () => unawaited(actions.signIn().catchError((Object _) {})),
              )
            else if (down)
              SetRow(
                key: const Key('connection-try'),
                label: l10n.connectionReconnect,
                labelColor: c.accent,
                leading: icon(Icons.refresh_rounded, c.accent),
                chevron: false,
                onTap: () {
                  ref.read(hapticsProvider).light();
                  unawaited(actions.tryAgain());
                },
              ),
            SetRow(
              key: const Key('connection-pair-again'),
              label: l10n.connectionPairAgain,
              leading: icon(Icons.qr_code_2_rounded, c.textMuted),
              chevron: false,
              onTap: () => unawaited(_pairAgain(context, ref)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SetGroup(
          children: [
            SetRow(
              key: const Key('connection-forget'),
              label: l10n.settingsForget,
              labelColor: c.danger,
              leading: icon(Icons.delete_outline_rounded, c.danger),
              chevron: false,
              onTap: () => unawaited(_forget(context, ref)),
            ),
          ],
        ),
        SetFoot(l10n.settingsForgetLine),
      ],
    );
  }

  /// Asks first (the old pairing is replaced), then pairs again at the same address; says how it went.
  Future<void> _pairAgain(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final box = info.boxName;
    final sure = await showConfirm(
      context,
      key: const Key('pair-again-dialog'),
      title: l10n.connectionPairAgainTitle(box),
      body: l10n.connectionPairAgainBody(box),
      confirmLabel: l10n.connectionPairAgain,
      destructive: true,
      confirmKey: const Key('pair-again-confirm'),
      cancelKey: const Key('pair-again-cancel'),
    );
    if (!sure || !context.mounted) return;
    final haptics = ref.read(hapticsProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    String said;
    try {
      await ref.read(connectionActionsProvider).pairAgain();
      haptics.notify();
      said = l10n.connectionPairAgainDone(box);
    } on Object {
      haptics.heavy();
      said = l10n.connectionPairAgainFailed;
    }
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(said), duration: const Duration(seconds: 3)));
  }

  /// Asks first, then the step-up (the platform's biometric, or the exact action where there is none), then forgets
  /// the box here and returns to Connect.
  Future<void> _forget(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final box = info.boxName;
    final sure = await showConfirm(
      context,
      key: const Key('forget-dialog'),
      title: l10n.forgetTitle(box),
      body: l10n.forgetBody(box),
      confirmLabel: l10n.forgetConfirm,
      destructive: true,
      confirmKey: const Key('forget-confirm'),
      cancelKey: const Key('forget-cancel'),
    );
    if (!sure || !context.mounted) return;
    final actions = ref.read(connectionActionsProvider);
    final action = l10n.connectionForgetStepUp(box);
    final attested = await actions.attest(
      reason: action,
      confirm: () async =>
          context.mounted && await confirmExactly(context, question: l10n.forgetTitle(box), action: action),
    );
    if (!attested || !context.mounted) return;
    ref.read(hapticsProvider).heavy();
    await actions.forget();
    if (context.mounted) context.go(Routes.sysop); // no box: home is Connect
  }
}

/// "Technical details": a disclosure over the box, address, this phone, API, versions, journal, last live and last
/// problem. A long press on it copies them all, for a bug report.
class _Details extends ConsumerStatefulWidget {
  const _Details({required this.info});

  final ConnectionInfo info;

  @override
  ConsumerState<_Details> createState() => _DetailsState();
}

class _DetailsState extends ConsumerState<_Details> {
  bool _open = false;

  List<(String, String)> _rows(BuildContext context) {
    final l10n = context.l10n;
    final info = widget.info;
    final lastLive = info.lastLive?.toLocal();
    return [
      (l10n.connectionBox, info.boxName),
      if (info.address != null) (l10n.connectionAddress, info.address!),
      if (info.deviceId != null) (l10n.connectionDevice, info.deviceId!),
      if (info.apiVersion != null) (l10n.connectionApi, info.apiVersion!),
      if (info.boxVersion != null) (l10n.connectionBoxVersion, info.boxVersion!),
      if (info.headSeq != null) (l10n.connectionJournal, info.headSeq!),
      if (lastLive != null) (l10n.connectionLastLive, l10n.connectionLastLiveAt(lastLive, lastLive)),
    ];
  }

  String? _problem(BuildContext context) {
    final p = widget.info.problem;
    if (p == null || widget.info.health == ConnectionHealth.live) return null;
    return context.l10n.linkProblem(p.kind.name, p.detail ?? '', p.boxApi ?? '', p.minApp ?? '', p.thisApp ?? '');
  }

  Future<void> _copy() async {
    final l10n = context.l10n;
    final problem = _problem(context);
    final text = [
      for (final (label, value) in _rows(context)) '$label: $value',
      if (problem != null) '${l10n.connectionProblem}: $problem',
    ].join('\n');
    ref.read(hapticsProvider).medium();
    final messenger = ScaffoldMessenger.maybeOf(context);
    await ref.read(linkActionsProvider).copy(text);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.connectionDetailsCopied), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final problem = _problem(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        SetGroup(
          children: [
            Semantics(
              expanded: _open,
              onLongPressHint: l10n.connectionDetailsCopied,
              child: SetRow(
                key: const Key('connection-details'),
                label: l10n.connectionDetails,
                chevron: false,
                trailing: AnimatedRotation(
                  turns: _open ? 0.25 : 0,
                  duration: still ? Duration.zero : const Duration(milliseconds: 160),
                  child: SbIcon('chev-right', color: c.textDim),
                ),
                onTap: () {
                  ref.read(hapticsProvider).selection();
                  setState(() => _open = !_open);
                },
                onLongPress: () => unawaited(_copy()),
              ),
            ),
            if (_open) ...[
              for (final (label, value) in _rows(context))
                GestureDetector(
                  onLongPress: () => unawaited(_copy()),
                  child: SetRow(label: label, value: value),
                ),
              if (problem != null)
                GestureDetector(
                  onLongPress: () => unawaited(_copy()),
                  child: SetRow(key: const Key('connection-problem'), label: l10n.connectionProblem, detail: problem),
                ),
            ],
          ],
        ),
        SetFoot(l10n.connectionDetailsFoot),
      ],
    );
  }
}
