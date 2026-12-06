import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/application/link_actions.dart';
import '../application/previews_provider.dart';
import '../domain/preview_rows.dart';
import 'preview_words.dart';

/// Says [text] briefly at the foot of the screen, optionally with a thumb-reachable [action] (such as Undo or Copy link).
void sayPreview(ScaffoldMessengerState? messenger, String text, {SnackBarAction? action, Duration? duration}) =>
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: action,
          duration: duration ?? (action != null ? const Duration(seconds: 5) : const Duration(seconds: 2)),
        ),
      );

/// Why preview writes cannot run now, in words for disabled context-sheet items.
String? manageUnableWords(BuildContext context, PreviewsManageUnable? unable) => switch (unable) {
  PreviewsManageUnable.noCapability => context.l10n.previewsUnableNoCapability,
  PreviewsManageUnable.notLive => context.l10n.previewsUnableNotLive,
  null => null,
};

/// A tap on a row does the obvious thing: a shared preview that answers opens at once in the browser view inside the
/// app; one that cannot open (down, or only detected) gives its sheet, which says why and what can be done.
Future<void> tapPreview(BuildContext context, PreviewRow row) async {
  final url = row.openUrl;
  if (url == null) return showPreviewSheet(context, row);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = context.l10n.previewsOpenFailed;
  final actions = ProviderScope.containerOf(context, listen: false).read(linkActionsProvider);
  if (!await actions.openInApp(url)) sayPreview(messenger, failed);
}

/// Copies [text] with a light haptic and says so.
Future<void> copyPreviewText(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final copied = context.l10n.previewsCopied;
  unawaited(HapticFeedback.lightImpact());
  await ProviderScope.containerOf(context, listen: false).read(linkActionsProvider).copy(text);
  sayPreview(messenger, copied);
}

/// Shares [text] through the system's share sheet, anchored on [anchor] (a tablet points at it).
void sharePreviewText(BuildContext context, String text, {Rect? anchor}) {
  final actions = ProviderScope.containerOf(context, listen: false).read(linkActionsProvider);
  unawaited(actions.share(text, origin: anchor));
}

/// Shares a detected dev server on [row.port] as a preview; moves it to Shared and offers its link at once.
Future<void> shareDetectedPreview(BuildContext context, PreviewRow row, {bool haptic = true}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final actionColor = SbColors.of(context).background;
  final container = ProviderScope.containerOf(context, listen: false);
  final actions = container.read(linkActionsProvider);
  if (haptic) unawaited(HapticFeedback.mediumImpact());
  final res = await container.read(previewsProvider.notifier).share(row.port);
  switch (res) {
    case PreviewShared(:final port, :final publicUrl):
      sayPreview(
        messenger,
        l10n.previewsSharedDone(port),
        action: publicUrl == null
            ? null
            : SnackBarAction(
                label: l10n.previewsCopyLink,
                textColor: actionColor,
                onPressed: () {
                  unawaited(HapticFeedback.lightImpact());
                  unawaited(actions.copy(publicUrl));
                  sayPreview(messenger, l10n.previewsCopied);
                },
              ),
      );
    case PreviewWriteFailed(:final message):
      sayPreview(messenger, message.isNotEmpty ? message : l10n.previewsShareFailed(row.port));
    case PreviewRemoved():
      break;
  }
}

/// Stops sharing [row]: confirms with an adaptive destructive dialog while the server still answers; removes at once
/// with an Undo snackbar when it is down.
Future<void> stopSharingPreview(BuildContext context, PreviewRow row) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final actionColor = SbColors.of(context).background;
  final container = ProviderScope.containerOf(context, listen: false);
  final notifier = container.read(previewsProvider.notifier);

  Future<bool> askConfirm() => showConfirm(
    context,
    key: const Key('preview-stop-confirm'),
    confirmKey: const Key('preview-stop-confirm-ok'),
    title: l10n.previewsStopConfirmTitle(previewName(row)),
    body: l10n.previewsStopConfirmBody(row.port),
    confirmLabel: l10n.previewsStopSharing,
    destructive: true,
  );

  if (row.alive) {
    if (!await askConfirm()) return;
    final res = await notifier.remove(row.port, confirm: true);
    switch (res) {
      case PreviewRemoved():
        unawaited(HapticFeedback.lightImpact());
        sayPreview(messenger, l10n.previewsStoppedDone(row.port));
      case PreviewWriteFailed(:final message):
        sayPreview(messenger, message.isNotEmpty ? message : l10n.previewsStopFailed(row.port));
      case PreviewShared():
        break;
    }
    return;
  }

  // Down preview: remove at once and offer Undo (which shares it again).
  final res = await notifier.remove(row.port);
  switch (res) {
    case PreviewRemoved():
      unawaited(HapticFeedback.lightImpact());
      sayPreview(
        messenger,
        l10n.previewsStoppedDone(row.port),
        action: SnackBarAction(
          label: l10n.previewsUndo,
          textColor: actionColor,
          onPressed: () => unawaited(_undoRemove(notifier, messenger, l10n, row.port)),
        ),
      );
    case PreviewWriteFailed(code: 'confirm_required'):
      // Server came back up since the last probe: ask the destructive confirm and retry.
      if (!context.mounted) return;
      if (!await askConfirm()) return;
      final retry = await notifier.remove(row.port, confirm: true);
      switch (retry) {
        case PreviewRemoved():
          unawaited(HapticFeedback.lightImpact());
          sayPreview(messenger, l10n.previewsStoppedDone(row.port));
        case PreviewWriteFailed(:final message):
          sayPreview(messenger, message.isNotEmpty ? message : l10n.previewsStopFailed(row.port));
        case PreviewShared():
          break;
      }
    case PreviewWriteFailed(:final message):
      sayPreview(messenger, message.isNotEmpty ? message : l10n.previewsStopFailed(row.port));
    case PreviewShared():
      break;
  }
}

Future<void> _undoRemove(
  PreviewsNotifier notifier,
  ScaffoldMessengerState? messenger,
  AppLocalizations l10n,
  int port,
) async {
  unawaited(HapticFeedback.lightImpact());
  final res = await notifier.share(port);
  switch (res) {
    case PreviewShared():
      sayPreview(messenger, l10n.previewsSharedDone(port));
    case PreviewWriteFailed(:final message):
      sayPreview(messenger, message.isNotEmpty ? message : l10n.previewsShareFailed(port));
    case PreviewRemoved():
      break;
  }
}

/// Confirms and removes all down shared previews, listing their names and ports in the confirm dialog.
Future<void> pruneDownPreviews(BuildContext context, List<PreviewRow> down) async {
  if (down.isEmpty) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final container = ProviderScope.containerOf(context, listen: false);
  final lines = [
    for (final r in down) previewName(r) == ':${r.port}' ? '• :${r.port}' : '• ${previewName(r)}  :${r.port}',
  ].join('\n');
  final sure = await showConfirm(
    context,
    key: const Key('preview-prune-confirm'),
    confirmKey: const Key('preview-prune-confirm-ok'),
    title: l10n.previewsPruneConfirmTitle(down.length),
    body: l10n.previewsPruneConfirmBody(lines),
    confirmLabel: l10n.previewsPruneConfirmAction,
    destructive: true,
  );
  if (!sure) return;
  final res = await container.read(previewsProvider.notifier).prune();
  switch (res) {
    case PreviewRemoved(:final removed):
      unawaited(HapticFeedback.lightImpact());
      sayPreview(messenger, l10n.previewsPrunedDone(removed.isEmpty ? down.length : removed.length));
    case PreviewWriteFailed(:final message):
      sayPreview(messenger, message.isNotEmpty ? message : l10n.previewsPruneFailed);
    case PreviewShared():
      break;
  }
}

/// Where [context]'s widget is on screen, to anchor the share sheet.
Rect? anchorOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size;
}

/// What the sheet of a preview offers.
enum _Choice { open, openExternally, copyLink, share, shareServer, copyCommand, stopSharing }

typedef _Entry = ({_Choice choice, Key key, String label, IconData icon, bool destructive, String? unable});

/// A long press on a row (after its haptic), or a tap on one that cannot open: a native bottom sheet with a drag
/// handle, titled with the preview's name and port. Shared: Open, Open in another app (while alive), Copy link, Share,
/// and Stop sharing (destructive, disabled with a reason when unavailable). Detected: Share as a preview (disabled with
/// a reason when unavailable) and Copy command. [anchor] anchors the system's share sheet on a tablet.
Future<void> showPreviewSheet(BuildContext context, PreviewRow row, {Rect? anchor}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final actions = ProviderScope.containerOf(context, listen: false).read(linkActionsProvider);
  final origin = anchor ?? anchorOf(context);
  final link = row.link;
  final open = row.openUrl;

  final choice = await showSbSheet<_Choice>(
    context,
    builder: (sheet, _) => Consumer(
      builder: (sheet, ref, _) {
        final unable = ref.watch(previewsManageUnableProvider);
        final why = manageUnableWords(sheet, unable);
        final message = switch (row) {
          PreviewRow(shared: false) =>
            unable == null ? l10n.previewsDetectedNoteManage : '${row.shareCommand}\n${l10n.previewsDetectedLine}',
          PreviewRow(health: PreviewHealth.down) => '${link ?? ''}\n${l10n.previewsDownLine}'.trim(),
          _ => link,
        };
        final main = <_Entry>[
          if (open != null) ...[
            (
              choice: _Choice.open,
              key: const Key('preview-open'),
              label: l10n.previewsOpen,
              icon: Icons.open_in_browser_rounded,
              destructive: false,
              unable: null,
            ),
            (
              choice: _Choice.openExternally,
              key: const Key('preview-open-external'),
              label: l10n.previewsOpenInAnotherApp,
              icon: Icons.open_in_new_rounded,
              destructive: false,
              unable: null,
            ),
          ],
          if (row.shared && link != null) ...[
            (
              choice: _Choice.copyLink,
              key: const Key('preview-copy'),
              label: l10n.previewsCopyLink,
              icon: Icons.content_copy_rounded,
              destructive: false,
              unable: null,
            ),
            (
              choice: _Choice.share,
              key: const Key('preview-share'),
              label: l10n.previewsShare,
              icon: shareIcon(sheet),
              destructive: false,
              unable: null,
            ),
          ],
          if (!row.shared) ...[
            (
              choice: _Choice.shareServer,
              key: const Key('preview-share-server'),
              label: l10n.previewsShareServer,
              icon: Icons.public_rounded,
              destructive: false,
              unable: why,
            ),
            (
              choice: _Choice.copyCommand,
              key: const Key('preview-copy-command'),
              label: l10n.previewsCopyCommand,
              icon: Icons.content_copy_rounded,
              destructive: false,
              unable: null,
            ),
          ],
        ];
        final destructive = <_Entry>[
          if (row.shared)
            (
              choice: _Choice.stopSharing,
              key: const Key('preview-stop-sharing'),
              label: l10n.previewsStopSharing,
              icon: Icons.link_off_rounded,
              destructive: true,
              unable: why,
            ),
        ];
        return _PreviewActionsSheet(
          title: previewName(row),
          port: row.port,
          message: message,
          main: main,
          destructive: destructive,
        );
      },
    ),
  );

  Future<void> copy(String text) async {
    unawaited(HapticFeedback.lightImpact());
    await actions.copy(text);
    sayPreview(messenger, l10n.previewsCopied);
  }

  switch (choice) {
    case _Choice.open:
      if (!await actions.openInApp(open!)) sayPreview(messenger, l10n.previewsOpenFailed);
    case _Choice.openExternally:
      if (!await actions.openExternally(open!)) sayPreview(messenger, l10n.previewsOpenFailed);
    case _Choice.copyLink:
      await copy(link!);
    case _Choice.share:
      await actions.share(link!, origin: origin);
    case _Choice.shareServer:
      if (context.mounted) await shareDetectedPreview(context, row);
    case _Choice.copyCommand:
      await copy(row.shareCommand);
    case _Choice.stopSharing:
      if (context.mounted) await stopSharingPreview(context, row);
    case null:
      break;
  }
}

class _PreviewActionsSheet extends StatelessWidget {
  const _PreviewActionsSheet({
    required this.title,
    required this.port,
    required this.message,
    required this.main,
    required this.destructive,
  });

  final String title;
  final int port;
  final String? message;
  final List<_Entry> main;
  final List<_Entry> destructive;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget group(List<_Entry> rows) => Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in rows.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 48),
                child: Container(height: 1, color: c.separator),
              ),
            _SheetRow(entry: e),
          ],
        ],
      ),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          key: const Key('preview-actions-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
                    ),
                  ),
                  if (title != ':$port') ...[
                    const SizedBox(width: 6),
                    Text(
                      ':$port',
                      style: SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.textDim),
                    ),
                  ],
                ],
              ),
            ),
            if (message != null && message!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textMuted),
                ),
              )
            else
              const SizedBox(height: 8),
            if (main.isNotEmpty) group(main),
            if (destructive.isNotEmpty) ...[const SizedBox(height: 12), group(destructive)],
          ],
        ),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final disabled = entry.unable != null;
    final fg = disabled ? c.textDim : (entry.destructive ? c.danger : c.text);
    final iconColor = disabled ? c.textDim : (entry.destructive ? c.danger : c.accent);
    return InkWell(
      key: entry.key,
      onTap: disabled ? null : () => Navigator.of(context).pop(entry.choice),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(entry.icon, size: 20, color: iconColor),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      entry.label,
                      style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w500, color: fg),
                    ),
                    if (entry.unable != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          entry.unable!,
                          style: SbTheme.sans(fontSize: 12, height: 16 / 12, color: c.textMuted),
                        ),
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

/// The platform's Share glyph: the square with an arrow on iOS, the three joined dots elsewhere.
IconData shareIcon(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => Icons.ios_share_rounded,
  _ => Icons.share_rounded,
};
