import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../sysop/application/commands.dart';
import '../../sysop/domain/sysop_home.dart';
import '../../sysop/presentation/command_words.dart';
import '../domain/sessions.dart';
import 'rename_sheet.dart';
import 'swipe_actions.dart';

/// What can be done to a parked session, in the order its context sheet offers them (Forget, destructive, last).
enum ParkedAction { wake, rename, forget }

void _say(ScaffoldMessengerState? messenger, String text) => messenger
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

typedef _Entry = ({ParkedAction action, String label, IconData icon, String? unable});

List<_Entry> _entries(BuildContext context, {required Unable? unable, required bool canPark}) {
  final l10n = context.l10n;
  final why = unable == null ? null : context.unableWords(unable);
  final writeWhy = why ?? (canPark ? null : l10n.parkUnsupported);
  return [
    (action: ParkedAction.wake, label: l10n.parkWake, icon: Icons.play_arrow_rounded, unable: why),
    (action: ParkedAction.rename, label: l10n.parkRename, icon: Icons.edit_rounded, unable: writeWhy),
    (action: ParkedAction.forget, label: l10n.parkForget, icon: Icons.delete_outline_rounded, unable: writeWhy),
  ];
}

/// The actions on a parked session (§0.5: a long press opens a context sheet): a haptic, then a sheet titled with its
/// sprite and name: Wake, Rename, and Forget, destructive, in a group of its own. What cannot be done now says why.
/// [onWake] wakes it, as the row's own Wake button does.
Future<void> showParkedActions(
  BuildContext context,
  WidgetRef ref,
  ParkedRow parked, {
  required VoidCallback onWake,
}) async {
  ref.read(hapticsProvider).medium();
  final chosen = await showSbSheet<ParkedAction>(
    context,
    builder: (sheet, _) => Consumer(
      builder: (sheet, ref, _) => _ParkedSheet(
        parked: parked,
        entries: _entries(sheet, unable: ref.watch(unableProvider), canPark: ref.watch(canParkProvider)),
      ),
    ),
  );
  if (chosen == null || !context.mounted) return;
  switch (chosen) {
    case ParkedAction.wake:
      onWake();
    case ParkedAction.rename:
      await renameParked(context, ref, parked);
    case ParkedAction.forget:
      await forgetParked(context, ref, parked);
  }
}

/// Renames [parked] in the agents' rename sheet; a refusal is said in a snackbar.
Future<void> renameParked(BuildContext context, WidgetRef ref, ParkedRow parked) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final commands = ref.read(sysopCommandsProvider);
  final failed = await showRenameSheetFor(
    context,
    title: parked.title,
    sprite: parked.sprite,
    heading: context.l10n.parkRenameTitle,
    rename: (title) => commands.renameParked(parked.pinId, title),
  );
  if (failed != null && context.mounted) _say(messenger, context.failureWords(failed.kind));
}

/// Forgets [parked] after the platform's destructive confirm, which says what is lost; nothing is sent when cancelled.
Future<void> forgetParked(BuildContext context, WidgetRef ref, ParkedRow parked) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  final words = context.failureWords;
  final sure = await showConfirm(
    context,
    key: const Key('parked-forget-confirm'),
    confirmKey: const Key('parked-forget-yes'),
    title: l10n.parkForgetTitle(parked.title),
    body: l10n.parkForgetBody,
    confirmLabel: l10n.parkForget,
    destructive: true,
  );
  if (!sure) return;
  try {
    await ref.read(sysopCommandsProvider).forgetParked(parked.pinId);
    ref.read(hapticsProvider).heavy();
    _say(messenger, l10n.parkForgot(parked.title));
  } on CommandFailure catch (f) {
    _say(messenger, words(f.kind));
  }
}

/// A parked row with its swipe actions (as in Mail): from the start edge, Wake; from the end, Forget, a full swipe
/// asking first. Screen readers get both as custom actions. Without a live link, none; Forget needs `agents.park`.
class ParkedSwipeActions extends ConsumerWidget {
  const ParkedSwipeActions({super.key, required this.parked, required this.onWake, required this.child});

  final ParkedRow parked;
  final VoidCallback onWake;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final live = ref.watch(unableProvider) == null;
    final canPark = ref.watch(canParkProvider);
    return SwipeActions(
      key: Key('swipe-parked-${parked.pinId}'),
      borderRadius: BorderRadius.circular(12),
      leading: [
        if (live)
          SwipeAction(
            key: Key('swipe-wake-${parked.pinId}'),
            label: l10n.parkWake,
            icon: Icons.play_arrow_rounded,
            color: c.accent,
            onPressed: onWake,
          ),
      ],
      trailing: [
        if (live && canPark)
          SwipeAction(
            key: Key('swipe-forget-${parked.pinId}'),
            label: l10n.parkForget,
            icon: Icons.delete_outline_rounded,
            color: c.danger,
            onPressed: () => unawaited(forgetParked(context, ref, parked)),
          ),
      ],
      child: child,
    );
  }
}

class _ParkedSheet extends StatelessWidget {
  const _ParkedSheet({required this.parked, required this.entries});

  final ParkedRow parked;
  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    Widget group(Iterable<_Entry> rows) => Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in rows.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 48),
                child: Container(height: 1, color: c.separator),
              ),
            _Row(entry: e),
          ],
        ],
      ),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          key: const Key('parked-actions'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SbSprite(parked.sprite, size: 16),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      parked.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SbTheme.mono(fontSize: 13, height: 16 / 13, fontWeight: FontWeight.w700, color: c.text),
                    ),
                  ),
                ],
              ),
            ),
            group(entries.where((e) => e.action != ParkedAction.forget)),
            const SizedBox(height: 12),
            group(entries.where((e) => e.action == ParkedAction.forget)),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final enabled = entry.unable == null;
    final destructive = entry.action == ParkedAction.forget;
    final tone = !enabled
        ? c.textDim
        : destructive
        ? c.danger
        : c.text;
    return InkWell(
      key: Key('parked-action-${entry.action.name}'),
      onTap: enabled ? () => Navigator.of(context).pop(entry.action) : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 22,
                child: Icon(entry.icon, size: 20, color: enabled ? (destructive ? c.danger : c.accent) : c.textDim),
              ),
              const SizedBox(width: 14),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.label,
                      style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: tone),
                    ),
                    if (entry.unable != null)
                      Text(
                        entry.unable!,
                        style: SbTheme.sans(fontSize: 12, height: 16 / 12, color: c.textDim),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
