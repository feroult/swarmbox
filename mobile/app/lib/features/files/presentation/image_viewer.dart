import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../application/file_viewer.dart';
import '../domain/file_doc.dart';
import 'file_states.dart';

/// How far down a picture is dragged before letting go closes it (or a fling).
const dismissDistance = 120.0;

/// The most a small picture is enlarged to fit the screen: past it, a picture is a blur of blown-up pixels.
const imageMaxUpscale = 4.0;

/// A picture no wider or taller than this is taken for pixel art (an icon, a sprite, a small chart): enlarged 2× or
/// more, it is drawn with nearest-neighbour sampling, so it stays sharp.
const imagePixelArtMax = 256.0;

/// A picture full screen, on black, as Photos shows one: fitted to the screen, pinch and double tap to zoom, swipe
/// sideways to the other pictures of its folder (or of the page it was tapped in), drag down to close, tap to hide or
/// show the bar (Back, the name and which of the pictures it is, Share, and the menu with Info).
class ImageViewer extends ConsumerStatefulWidget {
  const ImageViewer({super.key, required this.doc, required this.onShare, this.siblings, this.requested});

  final FileDoc doc;

  /// The pictures to swipe between, in order, when they are not its folder's (a Markdown page's pictures); null for
  /// the folder's.
  final List<String>? siblings;

  /// The path as it was asked for, to find the picture among [siblings] when the box spells it otherwise.
  final String? requested;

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

  /// Whether [_paths] came with the viewer ([ImageViewer.siblings]) rather than from the folder.
  bool _given = false;

  /// Each picture's size in pixels, once decoded: what Info says.
  final _pixels = <String, Size>{};

  @override
  void initState() {
    super.initState();
    _paths = [widget.doc.path];
    final given = widget.siblings;
    if (given != null && given.length > 1) {
      var at = given.indexOf(widget.doc.path);
      if (at < 0 && widget.requested != null) at = given.indexOf(widget.requested!);
      if (at >= 0) {
        _paths = [...given]..[at] = widget.doc.path;
        _index = at;
        _given = true;
      }
    }
    _pages = PageController(initialPage: _index);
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
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _drag = 0);
      return;
    }
    _dragFrom = _drag;
    unawaited(_settle.forward(from: 0));
  }

  void _close() => context.canPop() ? context.pop() : context.go('/');

  /// The picture's Info, in a sheet: its name, its size in pixels, its size in bytes and when it last changed.
  Future<void> _info(String path, String name) => showSbSheet<void>(
    context,
    builder: (_, _) => ImageInfoSheet(
      path: path,
      name: name,
      pixels: _pixels[path],
      facts: path == widget.doc.path ? (size: widget.doc.size, mtime: widget.doc.mtime) : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!_given) {
      ref.listen(imageSiblingsProvider(widget.doc.dir), (_, next) {
        final paths = next.value;
        if (paths != null && paths.length > 1) setState(() => _siblings(paths));
      });
      final now = ref.read(imageSiblingsProvider(widget.doc.dir)).value;
      if (now != null && now.length > 1 && _paths.length == 1) _siblings(now);
    }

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
                      onPixels: (size) => _pixels[_paths[i]] = size,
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
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 160),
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
                            AdaptiveMenuAnchor(
                              items: [
                                SbMenuItem(
                                  key: const Key('image-info'),
                                  label: l10n.viewerImageInfo,
                                  onSelected: () => unawaited(_info(path, name)),
                                ),
                              ],
                              builder: (context, open) => IconButton(
                                key: const Key('image-menu'),
                                tooltip: l10n.viewerImageMenu,
                                constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                                onPressed: open,
                                icon: isCupertino(context)
                                    ? SbIcon('more', size: 22, color: SbColors.onStage)
                                    : RotatedBox(
                                        quarterTurns: 1,
                                        child: SbIcon('more', size: 22, color: SbColors.onStage),
                                      ),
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

/// One picture, fitted to the screen (a small one enlarged up to [imageMaxUpscale], its pixels kept sharp when it is a
/// pixel picture). A double tap toggles between fitted and 1:1; a pinch zooms to 5× (or further, for a picture far
/// larger than the screen); when zoomed, a drag pans it.
class _ZoomPage extends ConsumerStatefulWidget {
  const _ZoomPage({
    super.key,
    required this.path,
    required this.bytes,
    required this.label,
    required this.onTap,
    required this.onZoom,
    required this.onPixels,
  });

  final String path;

  /// Already read (the picture the viewer opened on); null to read [path].
  final Uint8List? bytes;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoom;

  /// Told the picture's size in pixels once it is decoded.
  final ValueChanged<Size> onPixels;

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

  /// A picture smaller than the screen shown at its own size (1:1), after a double tap, instead of fitted.
  bool _actual = false;

  /// The pinch's zoom over how the picture is shown (1 when not zoomed).
  double _pinch = 1;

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
    final pinch = _transform.value.getMaxScaleOnAxis();
    final zoomed = pinch > 1.01;
    final sharpBefore = _filter;
    _pinch = pinch;
    if (_filter != sharpBefore) setState(() {});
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
      if (mounted && size != _pixels) {
        widget.onPixels(size);
        setState(() => _pixels = size);
      }
    }, onError: (_, _) {});
    stream.addListener(listener);
    return image;
  }

  /// How much the picture is scaled from 1:1 to fit the screen: below 1 when it is larger, at most [imageMaxUpscale].
  double? get _fitScale {
    final px = _pixels;
    if (px == null || px.isEmpty || _box.isEmpty) return null;
    final w = _box.width / px.width;
    final h = _box.height / px.height;
    return min(min(w, h), imageMaxUpscale);
  }

  /// Whether the fitted picture is enough larger than 1:1 that a double tap shows it at 1:1 by shrinking it.
  bool get _small => (_fitScale ?? 0) >= 1.25;

  /// How the picture is shown before any pinch: fitted, or at 1:1.
  double get _shown => _actual ? 1 : (_fitScale ?? 1);

  /// The sampling for the picture's scale on screen: a pixel picture (an icon, a sprite, a small chart) blown up 2× or
  /// more keeps its pixels sharp; anything else enlarged is smoothed, and a large picture shrunk is mipmapped.
  FilterQuality get _filter {
    final px = _pixels;
    if (px == null) return FilterQuality.medium;
    final scale = _shown * _pinch;
    if (scale >= 2 && max(px.width, px.height) <= imagePixelArtMax) return FilterQuality.none;
    return scale >= 1 ? FilterQuality.high : FilterQuality.medium;
  }

  void _animateTo(Matrix4 target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _zoom.stop();
      _transform.value = target;
      return;
    }
    _to = Matrix4Tween(
      begin: _transform.value,
      end: target,
    ).animate(CurvedAnimation(parent: _zoom, curve: Curves.easeOut));
    unawaited(_zoom.forward(from: 0));
  }

  /// A double tap toggles fitted and 1:1: a small picture shrinks to its own size (and back), a large one zooms to its
  /// own size where tapped (or 2.5× when 1:1 is hardly bigger). Zoomed by a pinch, it goes back to fitted.
  void _doubleTap() {
    unawaited(HapticFeedback.selectionClick());
    if (_transform.value.getMaxScaleOnAxis() > 1.01) {
      _animateTo(Matrix4.identity());
      if (_actual) setState(() => _actual = false);
      return;
    }
    if (_small) {
      setState(() => _actual = !_actual);
      return;
    }
    final fit = _fitScale;
    var factor = fit == null || fit >= 1 ? 2.5 : 1 / fit;
    if (factor < 1.25) factor = 2.5;
    final at = _doubleTapAt;
    _animateTo(
      Matrix4.identity()
        ..translateByDouble(-at.dx * (factor - 1), -at.dy * (factor - 1), 0, 1)
        ..scaleByDouble(factor, factor, 1, 1),
    );
  }

  Widget _picture(Uint8List b) {
    final image = _imageOf(b);
    final px = _pixels;
    Widget draw(BoxFit fit) => Image(
      key: const Key('image-picture'),
      image: image,
      fit: fit,
      gaplessPlayback: true,
      filterQuality: _filter,
      errorBuilder: (context, _, _) => _Failed(text: context.l10n.viewerImageFailed),
    );
    // Until its size is known: never stretched.
    if (px == null || _fitScale == null) return draw(BoxFit.scaleDown);
    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _shown),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        builder: (context, s, child) => SizedBox(width: px.width * s, height: px.height * s, child: child),
        child: draw(BoxFit.fill),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.bytes;
    final loaded = bytes != null ? AsyncValue<Uint8List>.data(bytes) : ref.watch(fileBytesProvider(widget.path));
    return LayoutBuilder(
      builder: (context, box) {
        _box = box.biggest;
        final fit = _fitScale;
        // Pinching in goes at least to 5×, and to 2× of 1:1 for a picture far larger than the screen.
        final maxScale = fit != null && fit < 1 ? max(5.0, 2 / fit) : 5.0;
        return GestureDetector(
          onTap: widget.onTap,
          onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
          onDoubleTap: _doubleTap,
          child: InteractiveViewer(
            transformationController: _transform,
            maxScale: maxScale,
            panEnabled: _wasZoomed,
            child: SizedBox.expand(
              child: Semantics(
                image: true,
                label: widget.label,
                child: loaded.when(
                  data: _picture,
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

/// A picture's Info: its name, its size in pixels, its size in bytes and when it last changed (each as soon as known).
class ImageInfoSheet extends ConsumerWidget {
  const ImageInfoSheet({super.key, required this.path, required this.name, this.pixels, this.facts});

  final String path;
  final String name;

  /// Its size in pixels, when decoded.
  final Size? pixels;

  /// Its file's size and time when the viewer has them already; else read from the box.
  final FileFacts? facts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final facts = this.facts ?? ref.watch(fileFactsProvider(path)).value;
    final px = pixels;
    final tag = Localizations.localeOf(context).toLanguageTag();
    final rows = <(Key, String, String)>[
      if (px != null)
        (
          const Key('image-info-dimensions'),
          l10n.viewerImageDimensions,
          l10n.viewerImagePixels(px.width.round(), px.height.round()),
        ),
      if (facts != null) ...[
        (const Key('image-info-size'), l10n.viewerImageSize, formatSize(facts.size)),
        (
          const Key('image-info-modified'),
          l10n.viewerImageModified,
          DateFormat.yMMMd(tag).add_Hm().format(facts.mtime.toLocal()),
        ),
      ],
    ];
    return SafeArea(
      top: false,
      child: Padding(
        key: const Key('image-info-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.mono(fontSize: 15, height: 21 / 15, fontWeight: FontWeight.w700, color: c.text),
            ),
            const SizedBox(height: 2),
            Text(
              path,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: c.textMuted),
            ),
            const SizedBox(height: 12),
            for (final (key, label, value) in rows)
              Container(
                key: key,
                constraints: const BoxConstraints(minHeight: 48),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.separator)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.textMuted),
                      ),
                    ),
                    Text(
                      value,
                      style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.text),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
