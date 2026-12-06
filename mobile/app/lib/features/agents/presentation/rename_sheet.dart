import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';
import '../../sysop/application/commands.dart';
import '../domain/agent_card.dart';

/// The longest name the box takes for a tab (`POST /agents/{id}/rename`).
const maxAgentTitle = 60;

/// Renames [agent]: a sheet over the keyboard with its name in a field, focused and selected, so typing replaces it;
/// the keyboard's Done (or Rename) sends it. Returns the failure to say when the box refused, else null.
Future<CommandFailure?> showRenameSheet(BuildContext context, AgentCard agent) => showSbSheet<CommandFailure?>(
  context,
  builder: (sheet, _) => Consumer(
    builder: (sheet, ref, _) => _RenameSheet(
      title: agent.title,
      sprite: agent.sprite,
      heading: sheet.l10n.agentRenameTitle,
      rename: (t) => ref.read(sysopCommandsProvider).renameAgent(agent.agentId, t),
    ),
  ),
);

/// The same sheet for anything else with a name the box keeps ([title], shown with its [sprite] under [heading]):
/// [rename] sends the new one. Returns the failure to say when the box refused, else null.
Future<CommandFailure?> showRenameSheetFor(
  BuildContext context, {
  required String title,
  required String sprite,
  required String heading,
  required Future<void> Function(String title) rename,
}) => showSbSheet<CommandFailure?>(
  context,
  builder: (sheet, _) => _RenameSheet(title: title, sprite: sprite, heading: heading, rename: rename),
);

class _RenameSheet extends StatefulWidget {
  const _RenameSheet({required this.title, required this.sprite, required this.heading, required this.rename});

  final String title;
  final String sprite;
  final String heading;
  final Future<void> Function(String title) rename;

  @override
  State<_RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends State<_RenameSheet> {
  late final _name = TextEditingController(text: widget.title)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.title.length);
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _title => _name.text.trim();
  bool get _canSend => !_sending && _title.isNotEmpty && _title != widget.title;

  Future<void> _send() async {
    if (!_canSend) {
      if (_title == widget.title) Navigator.of(context).pop();
      return;
    }
    final navigator = Navigator.of(context);
    setState(() => _sending = true);
    try {
      await widget.rename(_title);
      navigator.pop();
      unawaited(HapticFeedback.lightImpact());
    } on CommandFailure catch (f) {
      navigator.pop(f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          key: const Key('rename-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SbSprite(widget.sprite, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.heading,
                    style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('rename-field'),
              controller: _name,
              autofocus: true,
              maxLength: maxAgentTitle,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _send(),
              style: SbTheme.sans(fontSize: 16, height: 22 / 16, color: c.text),
              decoration: InputDecoration(
                hintText: l10n.agentRenameHint,
                filled: true,
                fillColor: c.surfaceRaised,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('rename-send'),
              onPressed: _canSend ? _send : null,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: Text(l10n.agentActionRename),
            ),
          ],
        ),
      ),
    );
  }
}
