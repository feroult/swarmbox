import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../common/application/link_actions.dart';
import '../domain/preview_rows.dart';
import 'preview_words.dart';

/// Says [text] briefly at the foot of the screen.
void sayPreview(ScaffoldMessengerState? messenger, String text) => messenger
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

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

/// Where [context]'s widget is on screen, to anchor the share sheet.
Rect? anchorOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size;
}

/// What the sheet of a preview offers.
enum _Choice { open, openExternally, copyLink, share, copyCommand }

/// A long press on a row (after its haptic), or a tap on one that cannot open: the platform's action sheet with the
/// preview as its title (a `CupertinoActionSheet` on iOS, a sheet of rows on Android). Shared: Open and Open in
/// another app (while it answers), Copy link, Share. Detected: the command that shares it, to copy. [anchor] is the
/// row, where the system's share sheet points on a tablet.
Future<void> showPreviewSheet(BuildContext context, PreviewRow row, {Rect? anchor}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final actions = ProviderScope.containerOf(context, listen: false).read(linkActionsProvider);
  final origin = anchor ?? anchorOf(context);
  final link = row.link;
  final open = row.openUrl;
  final message = switch (row) {
    PreviewRow(shared: false) => '${row.shareCommand}\n${l10n.previewsDetectedLine}',
    PreviewRow(health: PreviewHealth.down) => '${link ?? ''}\n${l10n.previewsDownLine}'.trim(),
    _ => link,
  };
  final choice = await showActionSheet<_Choice>(
    context,
    title: previewName(row),
    message: message,
    actions: [
      if (open != null) ...[
        SbAction(key: const Key('preview-open'), label: l10n.previewsOpen, value: _Choice.open),
        SbAction(
          key: const Key('preview-open-external'),
          label: l10n.previewsOpenInAnotherApp,
          value: _Choice.openExternally,
        ),
      ],
      if (row.shared && link != null) ...[
        SbAction(key: const Key('preview-copy'), label: l10n.previewsCopyLink, value: _Choice.copyLink),
        SbAction(key: const Key('preview-share'), label: l10n.previewsShare, value: _Choice.share),
      ],
      if (!row.shared)
        SbAction(key: const Key('preview-copy-command'), label: l10n.previewsCopyCommand, value: _Choice.copyCommand),
    ],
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
    case _Choice.copyCommand:
      await copy(row.shareCommand);
    case null:
      break;
  }
}

/// The platform's Share glyph: the square with an arrow on iOS, the three joined dots elsewhere.
IconData shareIcon(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => Icons.ios_share_rounded,
  _ => Icons.share_rounded,
};
