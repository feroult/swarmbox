import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';
import 'package:xterm/xterm.dart' as x;

import 'terminal_buffer.dart';

/// A tap on the terminal: the cell under the finger (column and line of the active buffer, from the top of its
/// scrollback), that line's text, and where the finger was (global).
typedef TerminalTap = void Function(int col, int line, String text, Offset global);

/// The live terminal, drawn natively: [buffer] in the app's mono type at [fontSize] (lines [lineHeight] times it), the
/// theme's [SbTermPalette] on [background]. It scrolls back with the platform's momentum, and offers "jump to live"
/// ([jumpLabel]) while scrolled up; new output keeps the bottom in view only when it is there. A long press selects
/// (a word, then drag), and lifting the finger opens the platform's copy menu (Copy; Paste and [copyScreenLabel] when
/// given). It never takes the keyboard: the app types elsewhere.
class SbTerminalSurface extends StatefulWidget {
  const SbTerminalSurface({
    super.key,
    required this.buffer,
    required this.fontSize,
    required this.lineHeight,
    required this.background,
    required this.jumpLabel,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.onJump,
    this.onCopied,
    this.onPaste,
    this.copyScreenLabel,
    this.onCopyScreen,
  });

  final TerminalBuffer buffer;
  final double fontSize;

  /// The line height as a multiple of [fontSize].
  final double lineHeight;
  final Color background;
  final EdgeInsets padding;

  /// The words of the pill that brings the live bottom back.
  final String jumpLabel;

  /// A tap that selected nothing.
  final TerminalTap? onTap;

  /// The pill was tapped (a haptic, for instance).
  final VoidCallback? onJump;

  /// The selection was copied.
  final VoidCallback? onCopied;

  /// Paste, in the copy menu; none when null.
  final VoidCallback? onPaste;

  /// The copy menu's item that copies the whole screen, and what it does with its lines.
  final String? copyScreenLabel;
  final ValueChanged<List<String>>? onCopyScreen;

  @override
  State<SbTerminalSurface> createState() => SbTerminalSurfaceState();
}

class SbTerminalSurfaceState extends State<SbTerminalSurface> {
  final _scroll = ScrollController();
  final _controller = x.TerminalController();
  final _menu = ContextMenuController();

  /// The view never takes the focus (the screen's own keys and field keep it).
  final _focus = FocusNode(canRequestFocus: false, skipTraversal: true);

  /// Scrolled up from the live bottom by more than a line.
  bool _away = false;

  /// The view, for where a tap lands in it (xterm 4.0.0 never calls its own onTapUp).
  final _view = GlobalKey<x.TerminalViewState>();

  /// The finger down now, when it may be a tap: where and when.
  (int, Offset, Duration)? _down;

  /// The buffer's reset seen last: a new terminal (a replay) starts at its live bottom, not at the old one's offset.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _controller.addListener(_onSelection);
    _generation = widget.buffer.generation;
    widget.buffer.addListener(_onBuffer);
  }

  @override
  void didUpdateWidget(SbTerminalSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.buffer != widget.buffer) {
      oldWidget.buffer.removeListener(_onBuffer);
      widget.buffer.addListener(_onBuffer);
      _onBuffer();
    }
  }

  void _onBuffer() {
    if (widget.buffer.generation == _generation) return;
    _generation = widget.buffer.generation;
    _controller.clearSelection();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    widget.buffer.removeListener(_onBuffer);
    _menu.remove();
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _controller
      ..removeListener(_onSelection)
      ..dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Whether the view is scrolled up from the live bottom.
  bool get scrolledBack => _away;

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final away = p.maxScrollExtent - p.pixels > widget.fontSize * widget.lineHeight * 1.5;
    if (away != _away) setState(() => _away = away);
  }

  void _onSelection() {
    if (_controller.selection == null) _menu.remove();
  }

  /// Back to the live bottom.
  void jumpToLive() {
    if (!_scroll.hasClients) return;
    widget.onJump?.call();
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _showMenu(Offset global) {
    final selection = _controller.selection;
    if (selection == null) return;
    final terminal = widget.buffer.terminal;
    _menu.show(
      context: context,
      contextMenuBuilder: (menu) => AdaptiveTextSelectionToolbar.buttonItems(
        anchors: TextSelectionToolbarAnchors(primaryAnchor: global),
        buttonItems: [
          ContextMenuButtonItem(
            type: ContextMenuButtonType.copy,
            onPressed: () {
              final text = terminal.buffer.getText(selection);
              _controller.clearSelection();
              _menu.remove();
              Clipboard.setData(ClipboardData(text: text)).then((_) => widget.onCopied?.call());
            },
          ),
          if (widget.onPaste != null)
            ContextMenuButtonItem(
              type: ContextMenuButtonType.paste,
              onPressed: () {
                _controller.clearSelection();
                _menu.remove();
                widget.onPaste!();
              },
            ),
          if (widget.copyScreenLabel != null && widget.onCopyScreen != null)
            ContextMenuButtonItem(
              label: widget.copyScreenLabel,
              onPressed: () {
                _controller.clearSelection();
                _menu.remove();
                widget.onCopyScreen!(widget.buffer.screenLines);
              },
            ),
        ],
      ),
    );
  }

  void _tap(Offset global) {
    final onTap = widget.onTap;
    final view = _view.currentState;
    if (onTap == null || view == null || !view.mounted) return;
    final render = view.renderTerminal;
    final cell = render.getCellOffset(render.globalToLocal(global));
    onTap(cell.x, cell.y, widget.buffer.lineText(cell.y), global);
  }

  x.TerminalTheme _theme(SbTermPalette p) {
    final a = p.ansi16;
    return x.TerminalTheme(
      cursor: p.fg,
      selection: p.index(4).withValues(alpha: 0.35),
      foreground: p.fg,
      background: widget.background,
      black: a[0],
      red: a[1],
      green: a[2],
      yellow: a[3],
      blue: a[4],
      magenta: a[5],
      cyan: a[6],
      white: a[7],
      brightBlack: a[8],
      brightRed: a[9],
      brightGreen: a[10],
      brightYellow: a[11],
      brightBlue: a[12],
      brightMagenta: a[13],
      brightCyan: a[14],
      brightWhite: a[15],
      searchHitBackground: a[3],
      searchHitBackgroundCurrent: a[11],
      searchHitForeground: widget.background,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final palette = SbTermPalette.of(context);
    final style = x.TerminalStyle(
      fontSize: widget.fontSize,
      height: widget.lineHeight,
      fontFamily: 'packages/${SbTheme.fontPackage}/${SbTheme.monoFamily}',
    );
    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              _down = (e.pointer, e.position, e.timeStamp);
            },
            onPointerMove: (e) {
              final d = _down;
              if (d != null && (e.position - d.$2).distance > 12) _down = null;
            },
            onPointerCancel: (_) => _down = null,
            // Lifting the finger after a long press (or a drag) that selected: the copy menu, where the finger was. A
            // short touch that did not move and selected nothing is a tap.
            onPointerUp: (e) {
              final d = _down;
              _down = null;
              if (_controller.selection != null) {
                _showMenu(e.position);
              } else if (d != null && d.$1 == e.pointer && e.timeStamp - d.$3 < const Duration(milliseconds: 400)) {
                _tap(e.position);
              }
            },
            child: ListenableBuilder(
              listenable: widget.buffer,
              builder: (context, _) => x.TerminalView(
                widget.buffer.terminal,
                key: _view,
                controller: _controller,
                scrollController: _scroll,
                focusNode: _focus,
                theme: _theme(palette),
                textStyle: style,
                padding: widget.padding,
                autoResize: false,
                readOnly: true,
                hardwareKeyboardOnly: true,
                // The box's TUIs scroll themselves; the app never sends what a wheel would type.
                simulateScroll: false,
                alwaysShowCursor: true,
                cursorType: x.TerminalCursorType.block,
                mouseCursor: SystemMouseCursors.basic,
              ),
            ),
          ),
        ),
        if (_away)
          Positioned(
            right: 12,
            bottom: 12,
            child: Semantics(
              button: true,
              label: widget.jumpLabel,
              excludeSemantics: true,
              child: Material(
                key: const Key('terminal-jump-live'),
                color: c.surfaceRaised,
                elevation: 3,
                shape: StadiumBorder(side: BorderSide(color: c.separatorStrong)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: jumpToLive,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.arrow_downward_rounded, size: 18, color: c.accentBright),
                          const SizedBox(width: 6),
                          Text(
                            widget.jumpLabel,
                            style: SbTheme.sans(fontSize: 14, fontWeight: FontWeight.w600, color: c.text),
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
    );
  }
}
