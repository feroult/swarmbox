import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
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

/// A long press on a row (after its haptic), or a tap on one that cannot open: the native action sheet with the
/// preview as its title. Shared: Open and Open in another app (while it answers), Copy link, Share. Detected: the
/// command that shares it, to copy.
Future<void> showPreviewSheet(BuildContext context, PreviewRow row, {Rect? anchor}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      final c = SbColors.of(sheet);
      final actions = ProviderScope.containerOf(sheet, listen: false).read(linkActionsProvider);
      void close() => Navigator.of(sheet).pop();
      Future<void> open(Future<bool> Function(String) how) async {
        close();
        if (!await how(row.openUrl!)) sayPreview(messenger, l10n.previewsOpenFailed);
      }

      Future<void> copy(String text) async {
        close();
        unawaited(HapticFeedback.lightImpact());
        await actions.copy(text);
        sayPreview(messenger, l10n.previewsCopied);
      }

      final link = row.link;
      final rows = <_Action>[
        if (row.openUrl != null) ...[
          _Action('preview-open', l10n.previewsOpen, Icons.open_in_browser_rounded, (_) {
            unawaited(open(actions.openInApp));
          }),
          _Action('preview-open-external', l10n.previewsOpenInAnotherApp, Icons.open_in_new_rounded, (_) {
            unawaited(open(actions.openExternally));
          }),
        ],
        if (row.shared && link != null) ...[
          _Action('preview-copy', l10n.previewsCopyLink, Icons.link_rounded, (_) => unawaited(copy(link))),
          _Action('preview-share', l10n.previewsShare, shareIcon(sheet), (r) {
            final origin = anchor ?? anchorOf(r);
            close();
            unawaited(actions.share(link, origin: origin));
          }),
        ],
        if (!row.shared)
          _Action('preview-copy-command', l10n.previewsCopyCommand, Icons.content_copy_rounded, (_) {
            unawaited(copy(row.shareCommand));
          }),
      ];
      final line = switch (row) {
        PreviewRow(shared: false) => l10n.previewsDetectedLine,
        PreviewRow(health: PreviewHealth.down) => l10n.previewsDownLine,
        _ => null,
      };
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            key: const Key('preview-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The title: the preview's name and port, then its address, as an action sheet's title.
              Text(
                previewName(row),
                textAlign: TextAlign.center,
                style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
              ),
              if (link != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    row.shared ? link : row.shareCommand,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.mono(fontSize: 12, height: 18 / 12, color: c.textMuted),
                  ),
                ),
              if (line != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Text(
                    line,
                    textAlign: TextAlign.center,
                    style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textDim),
                  ),
                ),
              const SizedBox(height: 12),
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
  );
}

/// The platform's Share glyph: the square with an arrow on iOS, the three joined dots elsewhere.
IconData shareIcon(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => Icons.ios_share_rounded,
  _ => Icons.share_rounded,
};

final class _Action {
  const _Action(this.key, this.label, this.icon, this.onTap);

  final String key;
  final String label;
  final IconData icon;

  /// Given the row's own context (Share anchors the system's sheet on it).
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
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    action.label, // sans 15/22 · 500, a list row
                    style: SbTheme.sans(fontSize: 15, height: 22 / 15, fontWeight: FontWeight.w500, color: c.accent),
                  ),
                ),
                const SizedBox(width: 12),
                ExcludeSemantics(child: Icon(action.icon, size: 20, color: c.accent)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
