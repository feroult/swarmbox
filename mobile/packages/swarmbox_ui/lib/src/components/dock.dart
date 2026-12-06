import 'package:material_ui/material_ui.dart';

import '../icons/icon.dart';
import '../sprites/sprite.dart';
import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'haptic.dart';

/// The agent a goal will name: the chip in the capsule (design.css `.target`).
final class SbTarget {
  const SbTarget({required this.sprite, required this.name});

  final String sprite;
  final String name;
}

/// The dock at the foot of the sysop's screens (design.css `.dock`): the capsule where you tell the sysop (with the
/// pointed agent as its target), Stop while a goal runs, and Speak, the strongest control (ux §1).
///
/// With a [controller] the capsule is a text field: what you type goes to [onSubmit], and while there is text Speak
/// gives its place to Send. Speak is **held to talk** ([onSpeakStart] on the press, [onSpeakEnd] on the release); a
/// slide to the left past [discardDistance] arms the discard ([onSpeakSlide]) and the release then discards
/// ([onSpeakEnd] with `discard: true`). A screen reader activates it with [onSpeak]. A control whose callback is null
/// is shown disabled. With [onHaptic] Speak is felt: [SbHaptic.medium] on the press, [SbHaptic.light] on the release,
/// and [SbHaptic.selection] each time the slide crosses the discard line.
class SbDock extends StatefulWidget {
  const SbDock({
    super.key,
    required this.placeholder,
    required this.speakLabel,
    this.target,
    this.onCapsule,
    this.onClearTarget,
    this.stopLabel,
    this.onStop,
    this.onSpeak,
    this.speakWithLabel = false,
    this.controller,
    this.focusNode,
    this.onSubmit,
    this.sendLabel = 'Send',
    this.onSpeakStart,
    this.onSpeakEnd,
    this.onSpeakSlide,
    this.recording = false,
    this.discardDistance = 72,
    this.speakEnabled = true,
    this.onHaptic,
    this.compact = false,
  });

  /// The compact dock of a phone on its side: one 48 px row with little space around it, so the content keeps most of
  /// the short screen. Every control keeps its 48 px target.
  final bool compact;

  /// Touch feedback for Speak's hold and slide; none without it.
  final SbHapticCallback? onHaptic;

  /// Speak can be used now; disabled it is dimmed, ignores a hold, and a tap still reaches [onSpeak] (to say why).
  final bool speakEnabled;

  /// What the empty capsule says: `Steer…`, `Tell the sysop…`.
  final String placeholder;
  final SbTarget? target;
  final VoidCallback? onCapsule;
  final VoidCallback? onClearTarget;

  /// Stop shows while a goal runs: give its label to show it.
  final String? stopLabel;
  final VoidCallback? onStop;

  final String speakLabel;

  /// Speak activated by a screen reader, or tapped where no hold is wired.
  final VoidCallback? onSpeak;

  /// Speak with its word, not only the microphone (the screens without Stop).
  final bool speakWithLabel;

  /// The capsule as a text field: its text.
  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// The typed text, sent (the keyboard's send, or Send); null: the field cannot send now.
  final ValueChanged<String>? onSubmit;

  /// Send's word, in place of Speak while there is text.
  final String sendLabel;

  /// Speak pressed: start listening.
  final VoidCallback? onSpeakStart;

  /// Speak released: send what was heard, or [discard] it (slid left, or the press was taken away).
  final void Function({required bool discard})? onSpeakEnd;

  /// The finger slid past [discardDistance] to the left (true) or came back (false).
  final ValueChanged<bool>? onSpeakSlide;

  /// Speak is held now: it shows pressed.
  final bool recording;
  final double discardDistance;

  /// The room around the dock's row: upright, and on a phone on its side ([compact]).
  static const padding = EdgeInsets.fromLTRB(12, 8, 12, 8);
  static const compactPadding = EdgeInsets.fromLTRB(12, 4, 12, 4);

  @override
  State<SbDock> createState() => _SbDockState();
}

class _SbDockState extends State<SbDock> {
  Offset? _down;
  bool _armed = false;

  bool get _holdable => widget.onSpeakStart != null && widget.speakEnabled;

  void _onDown(PointerDownEvent e) {
    if (!_holdable) return;
    _down = e.position;
    _armed = false;
    widget.onHaptic?.call(SbHaptic.medium);
    widget.onSpeakStart!();
  }

  void _onMove(PointerMoveEvent e) {
    final down = _down;
    if (down == null) return;
    final armed = e.position.dx - down.dx < -widget.discardDistance;
    if (armed != _armed) {
      _armed = armed;
      widget.onHaptic?.call(SbHaptic.selection);
      widget.onSpeakSlide?.call(armed);
    }
  }

  void _onEnd({required bool cancelled}) {
    if (_down == null) return;
    _down = null;
    widget.onHaptic?.call(SbHaptic.light);
    widget.onSpeakEnd?.call(discard: cancelled || _armed);
    _armed = false;
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final target = widget.target;
    final controller = widget.controller;
    final compact = widget.compact;
    final withLabel = widget.speakWithLabel;
    Widget capsuleText(BoxConstraints box) => Row(
      children: [
        if (target != null) ...[
          // The chip keeps its size, up to 70 % of the capsule: with large text its name is ellipsed and the
          // placeholder keeps the rest.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.7),
            child: _TargetChip(target: target, onClear: widget.onClearTarget),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: controller == null
              ? Text(
                  widget.placeholder, // sans 15, dim
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.sans(fontSize: 15, color: c.textDim),
                )
              : TextField(
                  key: const Key('dock-field'),
                  controller: controller,
                  focusNode: widget.focusNode,
                  enabled: widget.onSubmit != null,
                  maxLines: 1,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (text) {
                    if (text.trim().isNotEmpty) widget.onSubmit?.call(text);
                  },
                  onEditingComplete: () {}, // Enter keeps the focus and the keyboard
                  cursorColor: c.accent,
                  textAlignVertical: TextAlignVertical.center,
                  style: SbTheme.sans(fontSize: 15, color: c.text),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    border: InputBorder.none,
                    hintText: widget.placeholder,
                    hintMaxLines: 1,
                    hintStyle: SbTheme.sans(fontSize: 15, color: c.textDim),
                  ),
                ),
        ),
      ],
    );
    final capsule = Semantics(
      button: controller == null,
      label: controller == null ? widget.placeholder : null,
      child: GestureDetector(
        key: const Key('dock-capsule'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onCapsule,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.fromLTRB(target == null ? 16 : 8, 0, 16, 0),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
          child: LayoutBuilder(builder: (context, box) => capsuleText(box)),
        ),
      ),
    );
    final speak = Semantics(
      button: true,
      enabled: widget.speakEnabled,
      label: widget.speakLabel,
      onTap: widget.onSpeak,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: _onDown,
        onPointerMove: _onMove,
        onPointerUp: (_) => _onEnd(cancelled: false),
        onPointerCancel: (_) => _onEnd(cancelled: true),
        child: GestureDetector(
          key: const Key('dock-speak'),
          // Held to talk, a tap is not Speak (the hold handles it); a screen reader's tap still is ([Semantics.onTap]).
          onTap: _holdable ? null : widget.onSpeak,
          child: Opacity(
            opacity: widget.speakEnabled ? 1 : 0.4,
            child: Container(
              height: 48,
              padding: EdgeInsets.fromLTRB(withLabel ? 16 : 15, 0, withLabel ? 18 : 15, 0),
              decoration: BoxDecoration(
                color: widget.recording ? c.accent : c.accentStrong,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SbIcon('mic', color: c.onAccentStrong),
                  if (withLabel) ...[
                    const SizedBox(width: 8),
                    Text(
                      widget.speakLabel, // sans 15 · 600
                      style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600, color: c.onAccentStrong),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Widget send(String text) => Semantics(
      button: true,
      enabled: widget.onSubmit != null,
      label: widget.sendLabel,
      excludeSemantics: true,
      onTap: widget.onSubmit == null ? null : () => widget.onSubmit!(text),
      child: GestureDetector(
        key: const Key('dock-send'),
        onTap: widget.onSubmit == null ? null : () => widget.onSubmit!(text),
        child: Opacity(
          opacity: widget.onSubmit != null ? 1 : 0.4,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.accentStrong, borderRadius: BorderRadius.circular(14)),
            child: Text(
              widget.sendLabel, // sans 15 · 600, as Speak
              style: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600, color: c.onAccentStrong),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: compact ? SbDock.compactPadding : SbDock.padding,
      child: Row(
        children: [
          Expanded(child: capsule),
          if (widget.stopLabel != null) ...[
            const SizedBox(width: 8),
            _SquareButton(
              key: const Key('dock-stop'),
              label: widget.stopLabel!,
              background: c.dangerBg,
              onPressed: widget.onStop,
              child: SbIcon('stop', color: c.danger),
            ),
          ],
          const SizedBox(width: 8),
          if (controller == null)
            speak
          else
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) =>
                  controller.text.trim().isEmpty || widget.recording ? speak : send(controller.text),
            ),
        ],
      ),
    );
  }
}

/// The pointed agent in the capsule (design.css `.target`): its sprite and name; a tap clears it.
class _TargetChip extends StatelessWidget {
  const _TargetChip({required this.target, this.onClear});

  final SbTarget target;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      button: true,
      label: target.name,
      excludeSemantics: true,
      onTap: onClear,
      child: GestureDetector(
        key: const Key('dock-target'),
        behavior: HitTestBehavior.opaque,
        onTap: onClear,
        child: SizedBox(
          height: 48,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 32,
              padding: const EdgeInsets.fromLTRB(8, 0, 10, 0),
              decoration: BoxDecoration(color: c.accentBg, borderRadius: BorderRadius.circular(9)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SbSprite(target.sprite, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      target.name, // mono 12 · 700, the bright accent
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.mono(fontSize: 12, fontWeight: FontWeight.w700, color: c.accentBright),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stop: 48 × 48, radius 14 (design.css `.stop`).
class _SquareButton extends StatelessWidget {
  const _SquareButton({super.key, required this.label, required this.background, required this.child, this.onPressed});

  final String label;
  final Color background;
  final Widget child;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: label,
    excludeSemantics: true,
    onTap: onPressed,
    child: GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
        child: child,
      ),
    ),
  );
}
