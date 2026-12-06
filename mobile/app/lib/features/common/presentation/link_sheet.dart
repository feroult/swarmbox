import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../agent_detail/domain/terminal_links.dart';
import '../../sysop/application/commands.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/link_actions.dart';

void _say(ScaffoldMessengerState? messenger, String text) => messenger
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

/// A tap on a link of the terminal does the obvious thing: a web address opens at once in the browser view inside the
/// app; a path opens in the viewer when the box serves its files, and otherwise gives its action sheet.
Future<void> tapLink(BuildContext context, TerminalLink link, {String? cwd, String? agentId, Rect? anchor}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final target = link.target(cwd: cwd);
  if (link.isUrl) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failed = context.l10n.linkOpenFailed;
    if (!await container.read(linkActionsProvider).openInApp(target)) _say(messenger, failed);
    return;
  }
  final viewer = container.read(canViewFilesProvider) ? container.read(fileViewerProvider) : null;
  if (viewer != null) return viewer(link.viewTarget(cwd: cwd));
  return showLinkSheet(context, link, cwd: cwd, agentId: agentId, anchor: anchor);
}

/// A long press on a link: a light haptic, then the native action sheet with the link as its title. A web address:
/// Open, Open in another app, Copy, Share. A path (resolved against [cwd], the tab's folder, when relative): Open in
/// viewer (when the box serves its files), Copy path, Share path, Tell the sysop about this ([agentId], the tab).
/// [anchor] is where the link is drawn: the system's share sheet points at it on a tablet.
Future<void> longPressLink(BuildContext context, TerminalLink link, {String? cwd, String? agentId, Rect? anchor}) {
  unawaited(HapticFeedback.lightImpact());
  return showLinkSheet(context, link, cwd: cwd, agentId: agentId, anchor: anchor);
}

/// The action sheet of [link] (see [longPressLink]).
Future<void> showLinkSheet(BuildContext context, TerminalLink link, {String? cwd, String? agentId, Rect? anchor}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final target = link.target(cwd: cwd);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => Consumer(
      builder: (sheet, ref, _) {
        final c = SbColors.of(sheet);
        final actions = ref.read(linkActionsProvider);
        final viewer = ref.watch(canViewFilesProvider) ? ref.watch(fileViewerProvider) : null;
        void close() => Navigator.of(sheet).pop();
        Future<void> open(Future<bool> Function(String) how) async {
          close();
          if (!await how(target)) _say(messenger, l10n.linkOpenFailed);
        }

        Future<void> copy() async {
          close();
          await actions.copy(target);
          _say(messenger, l10n.linkCopied);
        }

        void share(BuildContext row) {
          final box = row.findRenderObject() as RenderBox?;
          final origin = anchor ?? (box == null ? null : box.localToGlobal(Offset.zero) & box.size);
          close();
          unawaited(actions.share(target, origin: origin));
        }

        final rows = <_Action>[
          if (link.isUrl) ...[
            _Action('link-open', l10n.linkOpen, (_) => unawaited(open(actions.openInApp))),
            _Action('link-open-external', l10n.linkOpenInAnotherApp, (_) => unawaited(open(actions.openExternally))),
            _Action('link-copy', l10n.linkCopy, (_) => unawaited(copy())),
            _Action('link-share', l10n.linkShare, share),
          ] else ...[
            if (viewer != null)
              _Action('link-open-viewer', l10n.linkOpenInViewer, (_) {
                close();
                viewer(link.viewTarget(cwd: cwd));
              }),
            _Action('link-copy', l10n.linkCopyPath, (_) => unawaited(copy())),
            _Action('link-share', l10n.linkSharePath, share),
            _Action('link-tell-sysop', l10n.linkTellSysop, (_) {
              close();
              unawaited(_tellSysop(context, target, agentId: agentId));
            }),
          ],
        ];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              key: const Key('link-sheet'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The title: the link, exactly (mono 13/20), as an action sheet's title.
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text(
                    target,
                    key: const Key('link-sheet-target'),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.mono(fontSize: 13, height: 20 / 13, color: c.textMuted),
                  ),
                ),
                // The actions as one grouped list, each row a 52 px target.
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, a) in rows.indexed) ...[
                        if (i > 0) Divider(height: 1, thickness: 1, color: c.separator),
                        _ActionRow(action: a),
                      ],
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

/// Tell the sysop about a path: a compose sheet over the keyboard, the path already written, sent as a goal about the
/// tab it came from.
Future<void> _tellSysop(BuildContext context, String path, {String? agentId}) async {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = await showModalBottomSheet<CommandFailure?>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => _TellSheet(path: path, agentId: agentId, messenger: messenger),
  );
  if (failed != null && context.mounted) _say(messenger, context.failureWords(failed.kind));
}

class _TellSheet extends ConsumerStatefulWidget {
  const _TellSheet({required this.path, required this.agentId, required this.messenger});

  final String path;
  final String? agentId;
  final ScaffoldMessengerState? messenger;

  @override
  ConsumerState<_TellSheet> createState() => _TellSheetState();
}

class _TellSheetState extends ConsumerState<_TellSheet> {
  late final _words = TextEditingController(text: '${widget.path} ');

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _words.text.trim();
    if (text.isEmpty) return;
    final navigator = Navigator.of(context);
    final sent = context.l10n.linkToldSysop;
    try {
      await ref.read(sysopCommandsProvider).sendGoal(text, agentHint: widget.agentId);
      navigator.pop();
      _say(widget.messenger, sent);
    } on CommandFailure catch (f) {
      navigator.pop(f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            key: const Key('link-tell-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.linkTellSysop,
                style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                decoration: BoxDecoration(color: c.quiet, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('link-tell-input'),
                        controller: _words,
                        autofocus: true,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => unawaited(_send()),
                        style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.text),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: l10n.linkTellSysopHint,
                          hintStyle: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textDim),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('link-tell-send'),
                      tooltip: l10n.dockSend,
                      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                      onPressed: () => unawaited(_send()),
                      icon: SbIcon('send', size: 16, color: c.accentBright),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _Action {
  const _Action(this.key, this.label, this.onTap);

  final String key;
  final String label;

  /// Given the row's own context (Share anchors the system's sheet on it when the link's place is not known).
  final void Function(BuildContext row) onTap;
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.action});

  final _Action action;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      button: true,
      container: true,
      child: InkWell(
        key: Key(action.key),
        onTap: () => action.onTap(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Text(
              action.label, // sans 15/22 · 500, a list row
              style: SbTheme.sans(fontSize: 15, height: 22 / 15, fontWeight: FontWeight.w500, color: c.accent),
            ),
          ),
        ),
      ),
    );
  }
}
