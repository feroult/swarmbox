// The platform-native primitives every screen builds on (mobile plan §0.5): a confirm, an action sheet, a sheet with
// a handle and detents, and a switch, each in the idiom of the platform it runs on: Cupertino on iOS (and macOS),
// Material 3 on Android (and elsewhere). The app shows dialogs and bottom sheets only through these helpers;
// scripts/check_imports.dart refuses a raw `AlertDialog` or `showModalBottomSheet` anywhere else.
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../l10n/l10n.dart';

/// Whether [context] should take the iOS idioms: the theme's platform is iOS or macOS.
bool isCupertino(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => true,
  _ => false,
};

/// Asks [title] (and [body]) with a confirm and a cancel; true only when the person confirmed. On iOS a
/// `CupertinoAlertDialog`, with the confirm in red when [destructive] (and Cancel then the bold default); on Android a
/// Material 3 dialog, with a red filled confirm when [destructive]. Dismissing it is Cancel.
Future<bool> showConfirm(
  BuildContext context, {
  required String title,
  String? body,
  required String confirmLabel,
  String? cancelLabel,
  bool destructive = false,
  Key? key,
  Key? confirmKey,
  Key? cancelKey,
  String? confirmIdentifier,
}) async {
  final sure = await showAdaptiveDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialog) => _Confirm(
      key: key,
      title: title,
      body: body,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel ?? dialog.l10n.cancel,
      destructive: destructive,
      confirmKey: confirmKey,
      cancelKey: cancelKey,
      confirmIdentifier: confirmIdentifier,
    ),
  );
  return sure ?? false;
}

class _Confirm extends StatelessWidget {
  const _Confirm({
    super.key,
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.destructive,
    required this.confirmKey,
    required this.cancelKey,
    required this.confirmIdentifier,
  });

  final String title;
  final String? body;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final Key? confirmKey;
  final Key? cancelKey;

  /// The confirm action's semantics identifier (UI automation and the screenshot walks; never read aloud).
  final String? confirmIdentifier;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    void answer(bool sure) => Navigator.of(context).pop(sure);
    Widget tagged(Widget action) =>
        confirmIdentifier == null ? action : Semantics(container: true, identifier: confirmIdentifier, child: action);
    if (isCupertino(context)) {
      // The iOS alert: title sans 17 · 600, the message sans 13, the actions sans 17 across its foot.
      return CupertinoAlertDialog(
        title: Text(
          title,
          style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600),
        ),
        content: body == null ? null : Text(body!, style: SbTheme.sans(fontSize: 13, height: 18 / 13)),
        actions: [
          CupertinoDialogAction(
            key: cancelKey,
            isDefaultAction: destructive,
            onPressed: () => answer(false),
            textStyle: SbTheme.sans(fontSize: 17, color: c.accent),
            child: Text(cancelLabel),
          ),
          tagged(
            CupertinoDialogAction(
              key: confirmKey,
              isDefaultAction: !destructive,
              isDestructiveAction: destructive,
              onPressed: () => answer(true),
              textStyle: SbTheme.sans(fontSize: 17, color: destructive ? c.danger : c.accent),
              child: Text(confirmLabel),
            ),
          ),
        ],
      );
    }
    // Material 3: title sans 17/22 · 600, the body sans 14/21 muted, Cancel as text and the confirm filled.
    return AlertDialog(
      scrollable: true,
      title: Text(
        title,
        style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
      ),
      content: body == null
          ? null
          : Text(
              body!,
              style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
            ),
      actions: [
        TextButton(
          key: cancelKey,
          onPressed: () => answer(false),
          style: TextButton.styleFrom(foregroundColor: c.accent, minimumSize: const Size(64, 48)),
          child: Text(cancelLabel),
        ),
        tagged(
          FilledButton(
            key: confirmKey,
            onPressed: () => answer(true),
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: c.background, elevation: 0)
                : null,
            child: Text(confirmLabel),
          ),
        ),
      ],
    );
  }
}

/// One choice of [showActionSheet]: what it says, what it answers, an `SbIcon` name (shown on Android) and whether it
/// destroys something (red).
class SbAction<T> {
  const SbAction({required this.label, required this.value, this.icon, this.destructive = false, this.key});

  final String label;
  final T value;
  final String? icon;
  final bool destructive;
  final Key? key;
}

/// Offers [actions] to choose from; the chosen one's value, or null when dismissed. On iOS a `CupertinoActionSheet`
/// with a separate Cancel; on Android a Material bottom sheet of rows, with a drag handle (dismissed by a swipe down,
/// the scrim or back).
Future<T?> showActionSheet<T>(
  BuildContext context, {
  String? title,
  String? message,
  required List<SbAction<T>> actions,
}) {
  if (isCupertino(context)) {
    return showCupertinoModalPopup<T>(
      context: context,
      builder: (sheet) {
        final c = SbColors.of(sheet);
        return CupertinoActionSheet(
          title: title == null ? null : Text(title, style: SbTheme.sans(fontSize: 13, fontWeight: FontWeight.w600)),
          message: message == null ? null : Text(message, style: SbTheme.sans(fontSize: 13)),
          actions: [
            for (final a in actions)
              CupertinoActionSheetAction(
                key: a.key,
                isDestructiveAction: a.destructive,
                onPressed: () => Navigator.of(sheet).pop(a.value),
                child: Text(a.label, style: SbTheme.sans(fontSize: 20, color: a.destructive ? c.danger : c.accent)),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(sheet).pop(),
            child: Text(
              sheet.l10n.cancel,
              style: SbTheme.sans(fontSize: 20, fontWeight: FontWeight.w600, color: c.accent),
            ),
          ),
        );
      },
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) {
      final c = SbColors.of(sheet);
      return FocusScope(
        autofocus: true,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
                      ),
                    ),
                  ),
                if (message != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      message,
                      style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.textMuted),
                    ),
                  ),
                for (final a in actions)
                  ListTile(
                    key: a.key,
                    minTileHeight: 56,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: a.icon == null
                        ? null
                        : SbIcon(a.icon!, size: 18, color: a.destructive ? c.danger : c.accent),
                    title: Text(
                      a.label,
                      style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: a.destructive ? c.danger : c.text),
                    ),
                    onTap: () => Navigator.of(sheet).pop(a.value),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Builds a sheet's content; [scroll] is the sheet's own controller when it has detents (give it to the content's
/// scrollable, so a drag at its top resizes the sheet), null otherwise.
typedef SbSheetBuilder = Widget Function(BuildContext context, ScrollController? scroll);

/// Opens a bottom sheet with a drag handle, swiped down to dismiss, whose content the keyboard pushes up.
///
/// Without [detents] it is as high as its content (at most the screen; the content scrolls). With [detents] (ascending
/// fractions of the screen, e.g. `[0.55, 1.0]`) it opens at the first and snaps between them: dragging the handle or
/// the [header], or the content's list at its top, moves it, and below the first it closes.
Future<T?> showSbSheet<T>(
  BuildContext context, {
  required SbSheetBuilder builder,
  Widget? header,
  List<double>? detents,
}) {
  assert(detents == null || (detents.isNotEmpty && detents.first > 0 && detents.last <= 1), 'detents in (0, 1]');
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // With detents the sheet's own DraggableScrollableSheet takes the drags (and closes below the first detent).
    enableDrag: detents == null,
    builder: (sheet) => _SbSheet(builder: builder, header: header, detents: detents),
  );
}

class _SbSheet extends StatefulWidget {
  const _SbSheet({required this.builder, required this.header, required this.detents});

  final SbSheetBuilder builder;
  final Widget? header;
  final List<double>? detents;

  @override
  State<_SbSheet> createState() => _SbSheetState();
}

class _SbSheetState extends State<_SbSheet> {
  final _sheet = DraggableScrollableController();
  double _height = 1;

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d) {
    if (!_sheet.isAttached) return;
    _sheet.jumpTo((_sheet.size - (d.primaryDelta ?? 0) / _height).clamp(0.02, widget.detents!.last));
  }

  /// Lets go of the handle: a flick goes on to the next detent in its direction, a slow release to the nearest; below
  /// the first, the sheet closes.
  void _settle(DragEndDetails d) {
    if (!_sheet.isAttached) return;
    final stops = [0.0, ...widget.detents!];
    final size = _sheet.size;
    final v = d.primaryVelocity ?? 0; // logical px/s, positive downwards
    final double target;
    if (v > 700) {
      target = stops.lastWhere((s) => s < size - 0.01, orElse: () => 0);
    } else if (v < -700) {
      target = stops.firstWhere((s) => s > size + 0.01, orElse: () => stops.last);
    } else {
      target = stops.reduce((a, b) => (a - size).abs() <= (b - size).abs() ? a : b);
    }
    if (target == 0) {
      Navigator.of(context).pop();
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _sheet.jumpTo(target);
    } else {
      _sheet.animateTo(target, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final detents = widget.detents;
    if (detents == null) {
      return FocusScope(
        autofocus: true,
        child: Padding(
          padding: EdgeInsets.only(bottom: insets),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Handle(),
              ?widget.header,
              Flexible(child: widget.builder(context, null)),
            ],
          ),
        ),
      );
    }
    return FocusScope(
      autofocus: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: LayoutBuilder(
          builder: (context, box) {
            _height = box.maxHeight;
            return DraggableScrollableSheet(
              controller: _sheet,
              expand: false,
              initialChildSize: detents.first,
              minChildSize: 0,
              maxChildSize: detents.last,
              snap: true,
              snapSizes: detents,
              builder: (context, scroll) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Out of the semantics tree: its drag would read as a scroll action there (which the web turns into a
                  // scrolling element that takes the pointer); the handle's own Semantics dismisses.
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onVerticalDragUpdate: _drag,
                    onVerticalDragEnd: _settle,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [const _Handle(), ?widget.header],
                    ),
                  ),
                  Expanded(child: widget.builder(context, scroll)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The sheet's grabber: 36 × 4 on the dim text, centred in a strip at the top; a tap dismisses (as Material's does).
class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    final sheetTheme = Theme.of(context).bottomSheetTheme;
    final size = sheetTheme.dragHandleSize ?? const Size(36, 4);
    return Semantics(
      key: const Key('sheet-handle'),
      button: true,
      label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      onTap: () => Navigator.of(context).maybePop(),
      child: SizedBox(
        height: 28,
        child: Center(
          child: Container(
            width: size.width,
            height: size.height,
            decoration: BoxDecoration(
              color: sheetTheme.dragHandleColor,
              borderRadius: BorderRadius.circular(size.height / 2),
            ),
          ),
        ),
      ),
    );
  }
}

/// An on/off switch in the platform's look: `CupertinoSwitch` on iOS, the Material 3 switch on Android, in the accent.
Widget adaptiveSwitch({Key? key, required bool value, required ValueChanged<bool>? onChanged}) => Builder(
  key: key,
  builder: (context) {
    final c = SbColors.of(context);
    if (isCupertino(context)) {
      return CupertinoSwitch(value: value, onChanged: onChanged, activeTrackColor: c.accent);
    }
    return Switch(value: value, onChanged: onChanged, activeTrackColor: c.accent, activeThumbColor: c.background);
  },
);

/// One item of [AdaptiveMenuButton] or [AdaptiveMenuAnchor]: what it says, its `SbIcon` name, what it does, and whether
/// it destroys something. [checked] (not null) makes it one of a set of choices, with a checkmark when true (the
/// platform's way to show a menu's current sort or view); [groupStart] begins a new group, under a separator.
class SbMenuItem {
  const SbMenuItem({
    required this.label,
    required this.onSelected,
    this.icon,
    this.destructive = false,
    this.key,
    this.checked,
    this.groupStart = false,
  });

  final String label;
  final VoidCallback onSelected;
  final String? icon;
  final bool destructive;
  final Key? key;
  final bool? checked;
  final bool groupStart;
}

/// The screen's menu of less frequent actions, in the platform's idiom: on iOS the pull-down menu of an ellipsis
/// button (`CupertinoMenuAnchor`, opened by a tap or a press and drag); on Android the app bar's overflow menu (⋮).
/// A 48 px target either way; [label] is what screen readers say for the button.
class AdaptiveMenuButton extends StatelessWidget {
  const AdaptiveMenuButton({super.key, required this.label, required this.items, this.buttonKey, this.identifier});

  final String label;
  final List<SbMenuItem> items;
  final Key? buttonKey;

  /// Its semantics identifier, for UI automation and the screenshot walks (never read aloud).
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    if (isCupertino(context)) {
      return AdaptiveMenuAnchor(
        items: items,
        // Its own node, labelled, whatever its row merges (a header that answers a long press merged it into the
        // title, and left an unlabelled button: M83).
        builder: (context, open) => Semantics(
          container: true,
          button: true,
          label: label,
          identifier: identifier,
          onTap: open,
          excludeSemantics: true,
          child: CupertinoButton(
            key: buttonKey,
            minimumSize: const Size(48, 48),
            padding: EdgeInsets.zero,
            onPressed: open,
            child: SbIcon('more', size: 22, color: c.accent),
          ),
        ),
      );
    }
    // The overflow's ⋮ (the app's own dots, upright: no icon font to load) as one labelled button node: a label on the
    // icon inside a popup button left Android with two nodes, ":More" and "button:More" (M93).
    return AdaptiveMenuAnchor(
      items: items,
      builder: (context, open) => Semantics(
        container: true,
        button: true,
        label: label,
        identifier: identifier,
        enabled: true,
        focusable: true,
        onTap: open,
        excludeSemantics: true,
        child: IconButton(
          key: buttonKey,
          onPressed: open,
          icon: RotatedBox(quarterTurns: 1, child: SbIcon('more', size: 22, color: c.textMuted)),
        ),
      ),
    );
  }
}

/// A menu hung from any widget ([builder]'s, given the function that opens it): iOS's pull-down menu
/// (`CupertinoMenuAnchor`, as a navigation title's menu or Back's history), Android's popup menu at the widget.
class AdaptiveMenuAnchor extends StatelessWidget {
  const AdaptiveMenuAnchor({super.key, required this.items, required this.builder});

  final List<SbMenuItem> items;
  final Widget Function(BuildContext context, VoidCallback open) builder;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    if (isCupertino(context)) {
      final checks = items.any((i) => i.checked != null);
      return CupertinoMenuAnchor(
        menuChildren: [
          for (final (index, i) in items.indexed) ...[
            if (i.groupStart && index > 0) const CupertinoMenuDivider(),
            CupertinoMenuItem(
              key: i.key,
              isDestructiveAction: i.destructive,
              onPressed: i.onSelected,
              leading: !checks
                  ? null
                  : (i.checked ?? false)
                  ? Icon(Icons.check_rounded, size: 18, color: c.text)
                  : const SizedBox.shrink(),
              trailing: i.icon == null ? null : SbIcon(i.icon!, size: 17, color: i.destructive ? c.danger : c.text),
              child: Text(i.label),
            ),
          ],
        ],
        builder: (context, controller, _) =>
            builder(context, () => controller.isOpen ? controller.close() : controller.open()),
      );
    }
    return Builder(
      builder: (anchor) => builder(anchor, () async {
        final box = anchor.findRenderObject() as RenderBox?;
        final overlay = Overlay.of(anchor).context.findRenderObject() as RenderBox?;
        if (box == null || overlay == null) return;
        final at = box.localToGlobal(Offset(0, box.size.height), ancestor: overlay);
        final index = await showMenu<int>(
          context: anchor,
          color: c.surfaceRaised,
          position: RelativeRect.fromRect(at & Size(box.size.width, 0), Offset.zero & overlay.size),
          items: _materialMenuEntries(anchor, items),
        );
        if (index != null) items[index].onSelected();
      }),
    );
  }
}

/// [items] as Material 3 popup menu rows: 48 px high, a checkmark before a chosen one, a divider before a group.
List<PopupMenuEntry<int>> _materialMenuEntries(BuildContext context, List<SbMenuItem> items) {
  final c = SbColors.of(context);
  final checks = items.any((i) => i.checked != null);
  return [
    for (final (index, i) in items.indexed) ...[
      if (i.groupStart && index > 0) const PopupMenuDivider(),
      PopupMenuItem<int>(
        key: i.key,
        value: index,
        height: 48,
        child: Row(
          children: [
            if (checks) ...[
              SizedBox(
                width: 20,
                child: (i.checked ?? false) ? Icon(Icons.check_rounded, size: 20, color: c.accent) : null,
              ),
              const SizedBox(width: 12),
            ],
            if (i.icon != null) ...[
              SbIcon(i.icon!, size: 17, color: i.destructive ? c.danger : c.textMuted),
              const SizedBox(width: 14),
            ],
            Flexible(
              child: Text(
                i.label,
                overflow: TextOverflow.ellipsis,
                style: SbTheme.sans(fontSize: 15, color: i.destructive ? c.danger : c.text),
              ),
            ),
          ],
        ),
      ),
    ],
  ];
}
