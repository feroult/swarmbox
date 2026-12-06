import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/connection/box_link.dart';

/// What can be done with a link from the terminal: open it (in the app's browser view or the system's browser), copy
/// it, share it. The only place that knows `url_launcher` and `share_plus`; tests override [linkActionsProvider].
final linkActionsProvider = Provider<LinkActions>((ref) => const LinkActions());

/// Opens a file of the box in the app's viewer; null while the app has none (M13), so Open in viewer is not offered.
final fileViewerProvider = Provider<void Function(String path)?>((ref) => null);

/// Whether a path can open in the viewer: the box serves its files (`meta.capabilities` has `files`) and the app has
/// the viewer.
final canViewFilesProvider = Provider<bool>((ref) {
  final link = ref.watch(boxLinkProvider);
  return link != null && link.capabilities.contains('files') && ref.watch(fileViewerProvider) != null;
});

class LinkActions {
  const LinkActions();

  /// In the browser view inside the app (SFSafariViewController, Custom Tabs); false when nothing could open it.
  Future<bool> openInApp(String url) => _launch(url, LaunchMode.inAppBrowserView);

  /// In the system's browser, outside the app.
  Future<bool> openExternally(String url) => _launch(url, LaunchMode.externalApplication);

  Future<void> copy(String text) => Clipboard.setData(ClipboardData(text: text));

  /// The system's share sheet; [origin] anchors it on a tablet.
  Future<void> share(String text, {Rect? origin}) =>
      SharePlus.instance.share(ShareParams(text: text, sharePositionOrigin: origin));

  static Future<bool> _launch(String url, LaunchMode mode) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) return false;
    try {
      return await launchUrl(uri, mode: mode);
    } on PlatformException {
      return false;
    } on ArgumentError {
      return false;
    }
  }
}
