import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/adaptive.dart';

/// The step-up where there is no biometric (the web, a desktop; sysop-first-design §11): a sheet with the exact action
/// and an explicit Confirm. True only when the person confirmed; dismissing it is Cancel.
Future<bool> confirmExactly(BuildContext context, {required String question, required String action}) async {
  final confirmed = await showSbSheet<bool>(
    context,
    builder: (sheet, _) {
      final c = SbColors.of(sheet);
      final l10n = sheet.l10n;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            key: const Key('step-up-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.stepUpTitle, // mono 10.5 · +0.1em, a label
                style: SbTheme.mono(fontSize: 10.5, height: 14 / 10.5, color: c.textDim).copyWith(letterSpacing: 1.05),
              ),
              const SizedBox(height: 8),
              Text(
                question, // sans 15/20 · 600, as the decision block's question
                style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  action, // mono 13/20: the action, exactly
                  key: const Key('step-up-action'),
                  style: SbTheme.mono(fontSize: 13, height: 20 / 13, color: c.text),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.stepUpWhy,
                style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      container: true,
                      identifier: 'step-up.confirm',
                      child: _SheetButton(
                        key: const Key('step-up-confirm'),
                        label: l10n.stepUpConfirm,
                        background: c.accentStrong,
                        foreground: c.onAccentStrong,
                        onPressed: () => Navigator.of(sheet).pop(true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SheetButton(
                      key: const Key('step-up-cancel'),
                      label: l10n.cancel,
                      background: c.quiet,
                      foreground: c.text,
                      onPressed: () => Navigator.of(sheet).pop(false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return confirmed ?? false;
}

/// The design's `.btn`: 44 high, radius 12, sans 15 · 600.
class _SheetButton extends StatelessWidget {
  const _SheetButton({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      minimumSize: const Size.fromHeight(44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: SbTheme.sans(fontSize: 15, fontWeight: FontWeight.w600),
      elevation: 0,
    ),
    child: Text(label),
  );
}
