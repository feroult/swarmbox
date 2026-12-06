import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../application/file_viewer.dart';
import '../domain/file_doc.dart';
import 'file_states.dart';

/// How far down a picture is dragged before letting go closes it (or a fling).
const dismissDistance = 120.0;

/// A picture full screen, on black, as Photos shows one: pinch and double tap to zoom, swipe sideways to the other
/// pictures of its folder, drag down to close, tap to hide or show the bar (Back, the name and which of the folder's
/// pictures it is, Share).
class ImageViewer extends ConsumerStatefulWidget {
  const ImageViewer({super.key, required this.doc, required this.onShare});

  final FileDoc doc;

  /// Shares the picture on screen (as a [FileDoc] of its path and name), the sheet anchored on [anchor].
  final void Function(FileDoc doc, BuildContext anchor) onShare;

  @override
  ConsumerState<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends ConsumerState<ImageViewer> with SingleTickerProviderStateMixin {
  late final PageController _pages;
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 180))
    ..addListener(() => setState(() => _drag = _dragFrom * (1 - Curves.easeOut.transform(_settle.value))));

  bool _chrome = true;
  bool _zoomed = false;
  double _drag = 0;
  double _dragFrom = 0;
  int _index = 0;

  /// The folder's pictures, once listed: [widget.doc]'s path alone until then (or when it is not among them).
  List<String> _paths = const [];

  @override
  void initState() {
    super.initState();
    _paths = [widget.doc.path];
    _pages = PageController();
  }

  @override
  void dispose() {
    _pages.dispose();
    _settle.dispose();
    super.dispose();
  }

  void _siblings(List<String> paths) {
    final at = paths.indexOf(widget.doc.path);
    if (at < 0 || (paths.length == _paths.length && _paths.length > 1)) return;
    _paths = paths;
    _index = at;
    if (_pages.hasClients) {
      _pages.jumpToPage(at);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients) _pages.jumpToPage(at);
      });
    }
  }

  String _nameOf(String path) => path.substring(path.lastIndexOf('/') + 1);

  void _dragUpdate(DragUpdateDetails d) {
    _settle.stop();
    setState(() => _drag = (_drag + d.delta.dy).clamp(-200.0, double.infinity));
  }

  void _dragEnd(DragEndDetails d) {
    if (_drag > dismissDistance || (d.primaryVelocity ?? 0) > 900) {
      unawaited(HapticFeedback.lightImpact());
      _close();
      return;
    }
    _dragFrom = _drag;
    unawaited(_settle.forward(from: 0));
  }

  void _close() => context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) {
    ref.listen(imageSiblingsProvider(widget.doc.dir), (_, next) {
      final paths = next.value;
      if (paths != null && paths.length > 1) setState(() => _siblings(paths));
    });
    final now = ref.read(imageSiblingsProvider(widget.doc.dir)).value;
    if (now != null && now.length > 1 && _paths.length == 1) _siblings(now);

    final l10n = context.l10n;
    final fade = (1 - (_drag.abs() / 400)).clamp(0.0, 1.0);
    final scale = (1 - (_drag.abs() / 2000)).clamp(0.8, 1.0);
    final path = _paths[_index.clamp(0, _paths.length - 1)];
    final name = _nameOf(path);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('image-viewer'),
        backgroundColor: SbColors.stage.withValues(alpha: fade),
        body: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              key: const Key('image-dismiss'),
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: _zoomed ? null : _dragUpdate,
              onVerticalDragEnd: _zoomed ? null : _dragEnd,
              child: Transform.translate(
                offset: Offset(0, _drag),
                child: Transform.scale(
                  scale: scale,
                  child: PageView.builder(
                    key: const Key('image-pages'),
                    controller: _pages,
                    physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                    itemCount: _paths.length,
                    onPageChanged: (i) {
                      unawaited(HapticFeedback.selectionClick());
                      setState(() {
                        _index = i;
                        _zoomed = false;
                      });
                    },
                    itemBuilder: (context, i) => _ZoomPage(
                      key: ValueKey(_paths[i]),
                      path: _paths[i],
                      bytes: _paths[i] == widget.doc.path ? widget.doc.bytes : null,
                      label: _nameOf(_paths[i]),
                      onTap: () => setState(() => _chrome = !_chrome),
                      onZoom: (z) {
                        if (z != _zoomed) setState(() => _zoomed = z);
                      },
                    ),
                  ),
                ),
              ),
            ),
            // The bar: over the picture, hidden by a tap (and while it is dragged away).
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                ignoring: !_chrome,
                child: AnimatedOpacity(
                  opacity: _chrome && _drag.abs() < 8 ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [SbColors.stage.withValues(alpha: 0.7), SbColors.stage.withValues(alpha: 0)],
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
                        child: Row(
                          children: [
                            IconButton(
                              key: const Key('back'),
                              tooltip: l10n.back,
                              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                              onPressed: _close,
                              icon: SbIcon('back', color: SbColors.onStage),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    name,
                                    key: const Key('image-name'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SbTheme.mono(
                                      fontSize: 14,
                                      height: 20 / 14,
                                      fontWeight: FontWeight.w700,
                                      color: SbColors.onStage,
                                    ),
                                  ),
                                  if (_paths.length > 1)
                                    Text(
                                      l10n.viewerImageCount(_index + 1, _paths.length),
                                      style: SbTheme.sans(
                                        fontSize: 12,
                                        height: 16 / 12,
                                        color: SbColors.onStage.withValues(alpha: 0.72),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Builder(
                              builder: (anchor) => IconButton(
                                key: const Key('viewer-share'),
                                tooltip: l10n.viewerShare,
                                constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                                onPressed: () => widget.onShare(
                                  FileDoc(
                                    path: path,
                                    name: name,
                                    dir: widget.doc.dir,
                                    kind: FileViewKind.image,
                                    mime: widget.doc.mime,
                                    size: 0,
                                    mtime: widget.doc.mtime,
                                  ),
                                  anchor,
                                ),
                                icon: Icon(shareIcon(context), size: 22, color: SbColors.onStage),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One picture: at its own size (1:1) when it is smaller than the screen, fitted to the screen when larger, never
/// blurred by stretching. A double tap toggles between fitted and 1:1 (where tapped); a pinch zooms to 5× (or further,
/// for a picture far larger than the screen); when zoomed, a drag pans it.
class _ZoomPage extends ConsumerStatefulWidget {
  const _ZoomPage({
    super.key,
    required this.path,
    required this.bytes,
    required this.label,
    required this.onTap,
    required this.onZoom,
  });

  final String path;

  /// Already read (the picture the viewer opened on); null to read [path].
  final Uint8List? bytes;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoom;

  @override
  ConsumerState<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends ConsumerState<_ZoomPage> with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  late final AnimationController _zoom = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  Animation<Matrix4>? _to;
  Offset _doubleTapAt = Offset.zero;

  /// The picture decoded from these bytes, and its size in pixels once known.
  Uint8List? _bytes;
  MemoryImage? _image;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  Size? _pixels;

  /// The size of the page it is drawn in, at the last layout.
  Size _box = Size.zero;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      final to = _to;
      if (to != null) _transform.value = to.value;
    });
    _transform.addListener(_reportZoom);
  }

  bool _wasZoomed = false;

  void _reportZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _wasZoomed) {
      _wasZoomed = zoomed;
      widget.onZoom(zoomed);
    }
  }

  @override
  void dispose() {
    _unlisten();
    _transform
      ..removeListener(_reportZoom)
      ..dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _unlisten() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _stream = null;
    _listener = null;
  }

  /// The image of [bytes] (the same one while they are the same), its size read once decoded.
  MemoryImage _imageOf(Uint8List bytes) {
    if (identical(bytes, _bytes) && _image != null) return _image!;
    _unlisten();
    _bytes = bytes;
    _pixels = null;
    final image = _image = MemoryImage(bytes);
    final stream = _stream = image.resolve(ImageConfiguration.empty);
    final listener = _listener = ImageStreamListener((info, _) {
      final size = Size(info.image.width.toDouble(), info.image.height.toDouble());
      info.dispose();
      if (mounted && size != _pixels) setState(() => _pixels = size);
    }, onError: (_, _) {});
    stream.addListener(listener);
    return image;
  }

  /// How much the fitted picture is scaled from 1:1: below 1 when it is larger than the screen.
  double? get _fitScale {
    final px = _pixels;
    if (px == null || px.isEmpty || _box.isEmpty) return null;
    final w = _box.width / px.width;
    final h = _box.height / px.height;
    return w < h ? w : h;
  }

  /// The zoom, from how it starts, that shows the other of fitted and 1:1.
  double get _toggleFactor {
    final fit = _fitScale;
    if (fit == null) return 2.5;
    // Smaller than the screen: it starts at 1:1, and the toggle fits it. Larger: it starts fitted, and the toggle
    // shows it at 1:1, or zooms in a little when 1:1 is hardly bigger.
    final factor = fit >= 1 ? fit : 1 / fit;
    return factor < 1.25 ? 2.5 : factor;
  }

  void _doubleTap() {
    unawaited(HapticFeedback.selectionClick());
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    final factor = _toggleFactor;
    final fit = _fitScale;
    // Fitting a small picture centres it; 1:1 of a large one keeps the tapped point under the finger.
    final at = fit != null && fit >= 1 ? _box.center(Offset.zero) : _doubleTapAt;
    final target = zoomed
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(-at.dx * (factor - 1), -at.dy * (factor - 1), 0, 1)
            ..scaleByDouble(factor, factor, 1, 1));
    _to = Matrix4Tween(
      begin: _transform.value,
      end: target,
    ).animate(CurvedAnimation(parent: _zoom, curve: Curves.easeOut));
    unawaited(_zoom.forward(from: 0));
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.bytes;
    final loaded = bytes != null ? AsyncValue<Uint8List>.data(bytes) : ref.watch(fileBytesProvider(widget.path));
    final fit = _fitScale;
    final factor = _toggleFactor;
    return LayoutBuilder(
      builder: (context, box) {
        _box = box.biggest;
        return GestureDetector(
          onTap: widget.onTap,
          onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
          onDoubleTap: _doubleTap,
          child: InteractiveViewer(
            transformationController: _transform,
            maxScale: factor * 2 > 5 ? factor * 2 : 5,
            panEnabled: _wasZoomed,
            child: SizedBox.expand(
              child: Semantics(
                image: true,
                label: widget.label,
                child: loaded.when(
                  data: (b) => Image(
                    key: const Key('image-picture'),
                    image: _imageOf(b),
                    // At its own size when smaller than the screen, fitted when larger: never stretched.
                    fit: BoxFit.scaleDown,
                    gaplessPlayback: true,
                    // Stretching a small picture (a zoom, or fitting it) takes the smooth filter; shrinking a large
                    // one, the mipmapped one.
                    filterQuality: fit != null && fit >= 1 ? FilterQuality.high : FilterQuality.medium,
                    errorBuilder: (context, _, _) => _Failed(text: context.l10n.viewerImageFailed),
                  ),
                  error: (_, _) => _Failed(text: context.l10n.viewerImageFailed),
                  loading: () => const Center(child: CircularProgressIndicator.adaptive()),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.broken_image_outlined, size: 40, color: SbColors.onStage.withValues(alpha: 0.6)),
        const SizedBox(height: 12),
        Text(
          text,
          style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: SbColors.onStage.withValues(alpha: 0.8)),
        ),
      ],
    ),
  );
}

/// The black stage while a picture loads.
class ImageStage extends StatelessWidget {
  const ImageStage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    key: Key('image-stage'),
    backgroundColor: SbColors.stage,
    body: Center(child: CircularProgressIndicator.adaptive()),
  );
}
