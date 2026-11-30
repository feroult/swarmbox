import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'hold_button.dart';

/// One block for every decision that is yours (design.css `.decision`; ux §1): an action of the sysop held for you
/// (screen 04) or its question (screen 03). The question in words, the time left, the exact text of the action, one
/// line of why, two buttons.
class SbDecisionBlock extends StatelessWidget {
  const SbDecisionBlock({
    super.key,
    required this.question,
    required this.primaryLabel,
    required this.secondaryLabel,
    this.timeLeft,
    this.command,
    this.risk,
    this.reasons = const [],
    this.detail,
    this.onPrimary,
    this.onSecondary,
    this.body,
    this.primaryHoldHint,
    this.onPrimaryTapHint,
  });

  /// When set, the primary button acts only when held (an approval's Allow), and this is how it says so to a screen
  /// reader (`Hold to allow`).
  final String? primaryHoldHint;

  /// A light tap on a held primary button: the screen says how to allow.
  final VoidCallback? onPrimaryTapHint;

  /// `Allow in shop-api?`
  final String question;

  /// `0:47`, in tabular figures; null without a deadline.
  final String? timeLeft;

  /// The whole action, exactly: what the primary button lets happen.
  final String? command;

  /// `high risk`, in the danger colour, before the [reasons].
  final String? risk;
  final List<String> reasons;

  /// A sentence under the question, in prose (the design's `.sub2`).
  final String? detail;

  /// What goes between the why and the buttons (a question's options).
  final Widget? body;

  final String primaryLabel;
  final String secondaryLabel;
  final VoidCallback? onPrimary;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final why = [?risk, ...reasons];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  question, // sans 15/20 · 600
                  style: SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
                ),
              ),
              if (timeLeft != null) ...[
                const SizedBox(width: 12),
                Text(
                  timeLeft!, // mono 11, tabular
                  style: SbTheme.mono(
                    fontSize: 11,
                    color: c.textDim,
                  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ],
            ],
          ),
          if (detail != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text(
                detail!,
                style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
              ),
            ),
          if (command != null)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Text(
                command!, // mono 13/20: the action, exactly
                style: SbTheme.mono(fontSize: 13, height: 20 / 13, color: c.text),
              ),
            ),
          if (why.isNotEmpty)
            Text.rich(
              TextSpan(
                style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                children: [
                  if (risk != null)
                    TextSpan(
                      text: risk,
                      style: TextStyle(color: c.danger),
                    ),
                  for (final (i, r) in reasons.indexed) TextSpan(text: (i == 0 && risk == null ? '' : ' · ') + r),
                ],
              ),
            ),
          if (body != null) Padding(padding: const EdgeInsets.only(top: 12), child: body),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: primaryHoldHint == null
                    ? _Button(
                        key: const Key('decision-primary'),
                        label: primaryLabel,
                        background: c.accentStrong,
                        foreground: c.onAccentStrong,
                        onPressed: onPrimary,
                      )
                    : SbHoldButton(
                        key: const Key('decision-primary'),
                        label: primaryLabel,
                        hint: primaryHoldHint!,
                        background: c.accentStrong,
                        foreground: c.onAccentStrong,
                        onConfirmed: onPrimary,
                        onTapHint: onPrimaryTapHint,
                      ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Button(
                  key: const Key('decision-secondary'),
                  label: secondaryLabel,
                  background: c.quiet,
                  foreground: c.text,
                  onPressed: onSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The design's `.btn`: 44 high, radius 12, sans 15 · 600.
class _Button extends StatelessWidget {
  const _Button({super.key, required this.label, required this.background, required this.foreground, this.onPressed});

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onPressed;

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
