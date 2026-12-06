import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/application/link_actions.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../application/highlight.dart';
import '../application/web_render.dart';
import '../domain/doc_links.dart';
import '../domain/file_doc.dart';
import '../domain/web_render_page.dart';
import 'code_view.dart';
import 'file_states.dart';
import 'web_surface.dart';

// THE APP'S ONLY WEBVIEW (M77). Everything the phone does not draw natively but must still show in place goes through
// [WebRenderView]: a Mermaid diagram of a Markdown page, and an `.html` file of the box. Nothing else in the app embeds
// a WebView (a web address opens in the system's in-app browser view, link_actions.dart). The page is loaded as a
// string, with a policy that fetches nothing (no network, not even the box: `webRenderPolicy`); Mermaid is bundled
// (`assets/web_render/`); a web page runs in an `<iframe sandbox="allow-scripts">` inside it (no same origin, no forms,
// no pop-ups), its links handed to the app. On the web build the WebView is itself a sandboxed `<iframe>`.

/// Asks a [WebRenderView] on screen for its diagram as a picture.
final class WebRenderController {
  WebSurfacePort? _port;
  Completer<Uint8List>? _image;

  /// The diagram as a PNG, in the theme's colours; fails when it cannot be drawn.
  Future<Uint8List> exportImage() {
    final port = _port;
    if (port == null) return Future.error(StateError('no diagram on screen'));
    _image?.completeError(StateError('replaced'));
    final image = _image = Completer<Uint8List>();
    port.send('export');
    return image.future.timeout(const Duration(seconds: 15), onTimeout: () => throw TimeoutException('export'));
  }

  void _received(Map<String, Object?> m) {
    final image = _image;
    if (image == null || image.isCompleted) return;
    switch (m['type']) {
      case 'image':
        _image = null;
        image.complete(base64Decode(m['data']! as String));
      case 'error':
        _image = null;
        image.completeError(StateError('${m['message']}'));
    }
  }
}

/// A diagram or a web page, drawn by the app's one WebView in the theme's colours (see the note at the top of this
/// file). [onSize] gets a diagram's own size once drawn; [onError] what Mermaid could not read; [onLink] a link the
/// page was asked to follow.
class WebRenderView extends ConsumerStatefulWidget {
  const WebRenderView({
    super.key,
    required this.kind,
    required this.source,
    required this.label,
    this.interactive = false,
    this.controller,
    this.onSize,
    this.onError,
    this.onLink,
  });

  final WebRenderKind kind;
  final String source;

  /// What a screen reader says of it.
  final String label;
  final bool interactive;
  final WebRenderController? controller;
  final void Function(Size size)? onSize;
  final void Function(String message)? onError;
  final void Function(String href)? onLink;

  @override
  ConsumerState<WebRenderView> createState() => _WebRenderViewState();
}

class _WebRenderViewState extends ConsumerState<WebRenderView> {
  final _port = WebSurfacePort();

  @override
  void initState() {
    super.initState();
    widget.controller?._port = _port;
  }

  @override
  void didUpdateWidget(WebRenderView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._port == _port) old.controller?._port = null;
      widget.controller?._port = _port;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._port == _port) widget.controller?._port = null;
    super.dispose();
  }

  void _message(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, Object?>) return;
    final exporting = widget.controller?._image != null;
    widget.controller?._received(decoded);
    switch (decoded['type']) {
      case 'size':
        final w = (decoded['width'] as num?)?.toDouble() ?? 0;
        final h = (decoded['height'] as num?)?.toDouble() ?? 0;
        widget.onSize?.call(Size(w, h));
      case 'error' when !exporting:
        widget.onError?.call('${decoded['message']}');
      case 'link':
        final href = decoded['href'];
        if (href is String) widget.onLink?.call(href);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    String? script;
    if (widget.kind == WebRenderKind.mermaid) {
      final loaded = ref.watch(mermaidScriptProvider);
      if (loaded.hasError) {
        WidgetsBinding.instance.addPostFrameCallback((_) => widget.onError?.call('${loaded.error}'));
        return const SizedBox.shrink();
      }
      script = loaded.value;
      if (script == null) return const SizedBox.expand();
    }
    final page = webRenderPage(
      kind: widget.kind,
      source: widget.source,
      theme: webThemeOf(c, dark: Theme.of(context).brightness == Brightness.dark),
      mermaidJs: script,
      interactive: widget.interactive,
    );
    final surface = ref.watch(webSurfaceProvider);
    return Semantics(
      key: const Key('web-render'),
      container: true,
      label: widget.label,
      child: surface(
        WebSurfaceSpec(
          page: page,
          interactive: widget.interactive,
          background: widget.kind == WebRenderKind.html ? const Color(0xFFFFFFFF) : diagramBackground(c),
          onMessage: _message,
          port: _port,
        ),
      ),
    );
  }
}

/// The theme's colours as the page takes them.
WebRenderTheme webThemeOf(SbColors c, {required bool dark}) => (
  dark: dark,
  background: _hex(diagramBackground(c)),
  surface: _hex(Color.alphaBlend(c.surfaceRaised, diagramBackground(c))),
  text: _hex(c.text),
  muted: _hex(c.textMuted),
  accent: _hex(c.accent),
  line: _hex(c.separatorStrong),
);

/// The well a diagram is drawn on, opaque (the theme's well is a shade over the page in the dark themes).
Color diagramBackground(SbColors c) => Color.alphaBlend(c.sunken, c.background);

String _hex(Color color) => '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// A ```mermaid block of a Markdown page: its source first, and Show diagram under it. Shown, the diagram fits the
/// page's width (a tap opens it full screen, to pinch and pan), with Share as image above and Show source under it.
class MermaidBlock extends ConsumerStatefulWidget {
  const MermaidBlock({super.key, required this.source});

  final String source;

  @override
  ConsumerState<MermaidBlock> createState() => _MermaidBlockState();
}

class _MermaidBlockState extends ConsumerState<MermaidBlock> {
  final _controller = WebRenderController();
  bool _shown = false;
  Size? _size;
  String? _error;

  void _show(bool shown) {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _shown = shown;
      _size = null;
      _error = null;
    });
  }

  void _open() {
    unawaited(HapticFeedback.lightImpact());
    unawaited(context.push(Routes.diagram(widget.source)));
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final text = widget.source;
    final ready = _shown && _size != null && _error == null;
    return Container(
      key: const Key('md-mermaid'),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.separator),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                _DiagramChip(label: l10n.viewerDiagram),
                const Spacer(),
                SelectionContainer.disabled(
                  child: ready
                      ? Builder(
                          builder: (anchor) => IconButton(
                            key: const Key('mermaid-share'),
                            tooltip: l10n.viewerDiagramShare,
                            constraints: const BoxConstraints.tightFor(width: 48, height: 44),
                            onPressed: () => unawaited(shareDiagram(anchor, ref, _controller)),
                            icon: Icon(shareIcon(context), size: 18, color: c.textMuted),
                          ),
                        )
                      : IconButton(
                          key: const Key('md-code-copy'),
                          tooltip: l10n.viewerCopyCode,
                          constraints: const BoxConstraints.tightFor(width: 48, height: 44),
                          onPressed: () async {
                            unawaited(HapticFeedback.lightImpact());
                            final copied = l10n.viewerCopied;
                            await ref.read(linkActionsProvider).copy(text);
                            if (context.mounted) sayBriefly(context, copied);
                          },
                          icon: Icon(Icons.copy_rounded, size: 18, color: c.textMuted),
                        ),
                ),
              ],
            ),
          ),
          if (_shown && _error == null)
            LayoutBuilder(
              builder: (context, box) {
                final s = _size;
                final width = box.maxWidth;
                // Its own height, never enlarged past it; a tall one fits a phone's screen, to open full screen.
                final height = s == null || s.width <= 0
                    ? 160.0
                    : (s.height * (width / s.width).clamp(0.0, 1.0)).clamp(96.0, 420.0);
                return Semantics(
                  button: true,
                  label: l10n.viewerDiagramFullScreen,
                  child: GestureDetector(
                    key: const Key('mermaid-diagram'),
                    behavior: HitTestBehavior.opaque,
                    onTap: ready ? _open : null,
                    child: SizedBox(
                      height: height,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          IgnorePointer(
                            child: WebRenderView(
                              kind: WebRenderKind.mermaid,
                              source: text,
                              label: l10n.viewerDiagram,
                              controller: _controller,
                              onSize: (size) {
                                if (mounted) setState(() => _size = size);
                              },
                              onError: (e) {
                                if (mounted) setState(() => _error = e);
                              },
                            ),
                          ),
                          if (s == null)
                            ColoredBox(
                              color: diagramBackground(c),
                              child: Center(
                                child: Semantics(
                                  label: l10n.viewerDiagramDrawing,
                                  child: const CircularProgressIndicator.adaptive(),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            )
          else
            _MermaidSource(text: text),
          if (_error != null)
            Padding(
              key: const Key('mermaid-error'),
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Text(
                l10n.viewerDiagramFailed(_error!),
                style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.danger),
              ),
            ),
          SelectionContainer.disabled(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: Row(
                children: [
                  if (!_shown || _error != null)
                    _BlockButton(
                      key: const Key('mermaid-show'),
                      icon: Icons.schema_outlined,
                      label: l10n.viewerDiagramShow,
                      onPressed: () => _show(true),
                    )
                  else ...[
                    _BlockButton(
                      key: const Key('mermaid-source'),
                      icon: Icons.code_rounded,
                      label: l10n.viewerShowSource,
                      onPressed: () => _show(false),
                    ),
                    const Spacer(),
                    _BlockButton(
                      key: const Key('mermaid-full'),
                      icon: Icons.open_in_full_rounded,
                      label: l10n.viewerDiagramFullScreen,
                      onPressed: ready ? _open : null,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shares the diagram of [controller] as a PNG through the system's sheet, anchored on [anchor].
Future<void> shareDiagram(BuildContext anchor, WidgetRef ref, WebRenderController controller) async {
  unawaited(HapticFeedback.lightImpact());
  final box = anchor.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  final failed = anchor.l10n.viewerShareFailed;
  final name = '${anchor.l10n.viewerDiagramFileName}.png';
  final actions = ref.read(linkActionsProvider);
  try {
    final png = await controller.exportImage();
    await actions.shareFile(png, name: name, mime: 'image/png', origin: origin);
  } on Object {
    if (anchor.mounted) sayBriefly(anchor, failed);
  }
}

class _DiagramChip extends StatelessWidget {
  const _DiagramChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schema_outlined, size: 14, color: c.accentBright),
          const SizedBox(width: 4),
          Text(
            label,
            style: SbTheme.sans(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, color: c.accentBright),
          ),
        ],
      ),
    );
  }
}

/// A word with its icon, at the block's foot: 48 high, in the accent.
class _BlockButton extends StatelessWidget {
  const _BlockButton({super.key, required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return TextButton.icon(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: c.accentBright,
        textStyle: SbTheme.sans(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}

/// The block's source, as code (no highlighter knows Mermaid), scrolling sideways.
class _MermaidSource extends StatelessWidget {
  const _MermaidSource({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final lines = highlightLines(text, null);
    return SingleChildScrollView(
      key: const Key('mermaid-code'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
      child: Text.rich(
        TextSpan(
          children: [
            for (final (i, l) in lines.indexed) ...[if (i > 0) const TextSpan(text: '\n'), codeLineSpan(c, l)],
          ],
        ),
        style: codeStyle(c),
        softWrap: false,
      ),
    );
  }
}

/// A diagram full screen, pushed over its page (Back, or the platform's back gesture, returns): pinch to zoom, drag to
/// pan, double tap to zoom in or back; Share as image in the bar.
class DiagramScreen extends ConsumerStatefulWidget {
  const DiagramScreen({super.key, required this.source});

  final String source;

  @override
  ConsumerState<DiagramScreen> createState() => _DiagramScreenState();
}

class _DiagramScreenState extends ConsumerState<DiagramScreen> {
  final _controller = WebRenderController();
  bool _drawn = false;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return Scaffold(
      key: const Key('diagram-screen'),
      backgroundColor: diagramBackground(c),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: c.background,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    const BackToSysop(),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.viewerDiagram,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SbTheme.sans(
                            fontSize: 17,
                            height: 22 / 17,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                          ),
                        ),
                      ),
                    ),
                    Builder(
                      builder: (anchor) => IconButton(
                        key: const Key('diagram-share'),
                        tooltip: l10n.viewerDiagramShare,
                        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                        onPressed: _drawn ? () => unawaited(shareDiagram(anchor, ref, _controller)) : null,
                        icon: Icon(shareIcon(context), size: 22, color: c.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(height: 1, color: c.separator),
            Expanded(
              child: WebRenderView(
                kind: WebRenderKind.mermaid,
                source: widget.source,
                label: l10n.viewerDiagram,
                interactive: true,
                controller: _controller,
                onSize: (_) {
                  if (mounted && !_drawn) setState(() => _drawn = true);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An `.html` file of the box, drawn as the page it is, in the sandbox (its scripts run, it reaches nothing); a tap on
/// a link opens it as the app opens links (a web address in the browser view, a file of the box in the viewer). The
/// viewer's View source shows its code instead.
class HtmlFileView extends ConsumerWidget {
  const HtmlFileView({super.key, required this.doc});

  final FileDoc doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) => WebRenderView(
    kind: WebRenderKind.html,
    source: doc.text ?? '',
    label: context.l10n.viewerHtmlPage(doc.name),
    interactive: true,
    onLink: (href) {
      final link = resolveDocLink(href, dir: doc.dir);
      switch (link.kind) {
        case DocLinkKind.web:
          unawaited(ref.read(linkActionsProvider).openInApp(link.target));
        case DocLinkKind.file:
          unawaited(context.push(Routes.fileView(link.target)));
        case DocLinkKind.anchor || DocLinkKind.other:
          break;
      }
    },
  );
}
