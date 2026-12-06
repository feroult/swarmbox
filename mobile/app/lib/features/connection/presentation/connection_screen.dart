import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../application/connection_provider.dart';
import '../domain/connection_info.dart';

/// The link to the box: its state, what to do about it, and the facts a person (or a bug report) needs. Opened from
/// Settings, or by a tap on screen 04's head. The facts are in the design's set rows (design.css `.set-row`).
class ConnectionScreen extends ConsumerWidget {
  const ConnectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final info = ref.watch(connectionInfoProvider);
    return ScreenFrame(
      title: l10n.connectionTitle,
      child: info == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _State(info: info),
                const SizedBox(height: 16),
                _Facts(info: info),
              ],
            ),
    );
  }
}

class _State extends ConsumerWidget {
  const _State({required this.info});

  final ConnectionInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final (word, dot, color) = switch (info.health) {
      ConnectionHealth.live => (l10n.connectionLive, SbDot.done, c.success),
      ConnectionHealth.connecting => (l10n.connectionConnecting, SbDot.working, c.text),
      ConnectionHealth.reconnecting => (l10n.connectionReconnecting, SbDot.blocked, c.warning),
      ConnectionHealth.needsLogin => (l10n.connectionNeedsLogin, SbDot.error, c.danger),
      ConnectionHealth.incompatible => (l10n.connectionIncompatible, SbDot.error, c.danger),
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
    final canAct = info.source == ConnectionSource.paired && info.health != ConnectionHealth.live;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SbStateDot(dot),
            const SizedBox(width: 10),
            Text(
              word, // a state: sans 20/26 · 600
              key: const Key('connection-state'),
              style: SbTheme.sans(fontSize: 20, height: 26 / 20, fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          line,
          style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
        ),
        if (canAct) ...[
          const SizedBox(height: 16),
          if (info.health == ConnectionHealth.needsLogin && info.canSignIn)
            FilledButton(
              key: const Key('connection-sign-in'),
              onPressed: () => ref.read(connectionActionsProvider).signIn().catchError((Object _) {}),
              child: Text(l10n.connectionSignIn),
            )
          else
            FilledButton(
              key: const Key('connection-try'),
              onPressed: () => ref.read(connectionActionsProvider).tryAgain(),
              child: Text(info.halted ? l10n.connectionTryAgain : l10n.connectionTryNow),
            ),
        ],
      ],
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.info});

  final ConnectionInfo info;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final lastLive = info.lastLive?.toLocal();
    final rows = <(String, String)>[
      (l10n.connectionBox, info.boxName),
      if (info.address != null) (l10n.connectionAddress, info.address!),
      if (info.deviceId != null) (l10n.connectionDevice, info.deviceId!),
      if (info.apiVersion != null) (l10n.connectionApi, info.apiVersion!),
      if (info.boxVersion != null) (l10n.connectionBoxVersion, info.boxVersion!),
      if (info.headSeq != null) (l10n.connectionJournal, info.headSeq!),
      if (lastLive != null) (l10n.connectionLastLive, l10n.connectionLastLiveAt(lastLive, lastLive)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ColoredBox(
            color: c.surfaceRaised,
            child: Column(
              children: [
                for (final (i, (label, value)) in rows.indexed) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 14),
                      child: Container(height: 1, color: c.separator),
                    ),
                  Semantics(
                    container: true,
                    label: '$label: $value',
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.text),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: SelectionArea(
                                child: Text(
                                  value, // .set-row .v: mono 12, dim; selectable for a bug report
                                  textAlign: TextAlign.end,
                                  style: SbTheme.mono(fontSize: 12, height: 20 / 12, color: c.textDim),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (info.problem != null && info.health != ConnectionHealth.live) ...[
          const SizedBox(height: 16),
          Text(
            l10n.connectionProblem,
            style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
          ),
          const SizedBox(height: 6),
          SelectableText(
            _problemWords(context, info.problem!), // mono 12, as a log line
            key: const Key('connection-problem'),
            style: SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.textDim),
          ),
        ],
      ],
    );
  }
}

/// The link's last problem in the app's language, with the client's technical words as they are.
String _problemWords(BuildContext context, ConnectionProblem p) =>
    context.l10n.linkProblem(p.kind.name, p.detail ?? '', p.boxApi ?? '', p.minApp ?? '', p.thisApp ?? '');
