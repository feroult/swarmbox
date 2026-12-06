import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// The keyboard's selection, drawn as iPadOS and Android draw it: an accent ring around what has the focus, shown only
/// once a hardware key moved it (Flutter's traditional highlight mode); a touch hides it again. The rows' own focus
/// tint is too faint on the tinted cards to say where the arrows are.
///
/// On a touch platform (the theme's: iOS or Android, `?platform=` on the web included) the app starts in touch mode, as
/// a phone does, even where the browser under it says desktop: nothing is drawn focused or selected until a hardware key
/// is pressed. Hover colours are off there too (`SbTheme.family`), so a mouse resting over a row does not select it.
///
/// Text fields (their caret says it) and whole screens (a focus scope, or a node as big as half the window) get no
/// ring.
class FocusRing extends StatefulWidget {
  const FocusRing({super.key, required this.child});

  final Widget child;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  final _overlayKey = GlobalKey();
  bool _following = false;
  bool _startedTouch = false;
  Rect? _rect;

  @override
  void initState() {
    super.initState();
    FocusManager.instance
      ..addListener(_update)
      ..addHighlightModeListener(_onMode);
  }

  @override
  void dispose() {
    FocusManager.instance
      ..removeListener(_update)
      ..removeHighlightModeListener(_onMode);
    _following = false;
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_startedTouch && SbTheme.isTouch(Theme.of(context).platform)) {
      _startedTouch = true;
      // After this frame: the mode's listeners (every ink response) may rebuild, which they cannot during a build.
      SchedulerBinding.instance.addPostFrameCallback((_) => _startInTouchMode());
    }
  }

  void _onMode(FocusHighlightMode _) => _update();

  FocusNode? _target() {
    if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional) return null;
    final node = primaryFocus;
    final ctx = node?.context;
    if (node == null || node is FocusScopeNode || ctx == null || !ctx.mounted) return null;
    if (ctx.widget is EditableText || ctx.findAncestorStateOfType<EditableTextState>() != null) return null;
    return node;
  }

  /// Starts or stops following the focus: while a ring shows, after every frame drawn anyway (it scrolls and animates
  /// with its row), never asking for frames of its own.
  void _update() {
    final on = _target() != null;
    if (on && !_following) {
      _following = true;
      SchedulerBinding.instance.addPostFrameCallback(_afterFrame);
    }
    _measure();
  }

  void _afterFrame(Duration _) {
    if (!mounted || _target() == null) {
      _following = false;
      if (mounted) _measure();
      return;
    }
    _measure();
    SchedulerBinding.instance.addPostFrameCallback(_afterFrame);
  }

  void _measure() {
    final node = _target();
    final box = _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    Rect? rect;
    if (node != null && box != null && box.hasSize) {
      final global = node.rect;
      rect = Rect.fromPoints(box.globalToLocal(global.topLeft), box.globalToLocal(global.bottomRight));
      // A whole screen holding the focus (the terminal, to take its keys) is not a selection.
      if (rect.isEmpty || rect.width * rect.height > box.size.width * box.size.height / 2) {
        rect = null;
      } else {
        // Just outside its row, but inside the window: a full-width row keeps its ring's sides.
        rect = rect.inflate(3).intersect((Offset.zero & box.size).deflate(1.5));
        if (rect.isEmpty) rect = null; // scrolled out of the window
      }
    }
    if (rect != _rect && mounted) setState(() => _rect = rect);
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    return Stack(
      key: _overlayKey,
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (rect != null)
          Positioned.fromRect(
            key: const Key('focus-ring'),
            rect: rect,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: SbColors.of(context).accent, width: 2.5),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Puts the focus highlights in touch mode until the next hardware key, when nothing has said otherwise yet: Flutter
/// starts a desktop browser in traditional mode, and a mouse never changes it. Switching the strategy there and back
/// is the only public way: with no interaction seen, the automatic strategy keeps the mode it finds.
void _startInTouchMode() {
  final focus = FocusManager.instance;
  if (focus.highlightStrategy != FocusHighlightStrategy.automatic) return;
  focus
    ..highlightStrategy = FocusHighlightStrategy.alwaysTouch
    ..highlightStrategy = FocusHighlightStrategy.automatic;
}
