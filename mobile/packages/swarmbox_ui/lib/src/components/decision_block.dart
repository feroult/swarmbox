import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import '../tokens/term_palette.dart';
import 'haptic.dart';
import 'hold_button.dart';

/// One block for every decision that is yours (design.css `.decision`; ux §1): an action of the sysop held for you
/// (screen 04) or its question (screen 03). The question in words, the time left, the exact text of the action, one
/// line of why, two buttons.
class SbDecisionBlock extends StatelessWidget {
  const SbDecisionBlock({
    super.key,
    required this.question,
    this.primaryLabel,
    this.secondaryLabel,
    this.timeLeft,
    this.command,
    this.risk,
    this.reasons = const [],
    this.detail,
    this.onPrimary,
    this.onSecondary,
    this.onHaptic,
    this.body,
    this.primaryHoldHint,
    this.onPrimaryTapHint,
    this.footer,
    this.footerAlarm = false,
    this.warn = false,
    this.after,
  });

  /// The gold prototype's `.risk-card`: amber ground and line, the question in amber, the command on the terminal's
  /// well with [risk] as a red tag at its end, Hold filling an outlined button with the accent.
  final bool warn;

  /// What goes under the buttons (a dialog's other keys).
  final Widget? after;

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

  /// The buttons' words; a block without them (a question answered by its options) has no button row.
  final String? primaryLabel;
  final String? secondaryLabel;

  /// A line under the buttons: why they are disabled, or what went wrong (in the danger colour when [footerAlarm]).
  final String? footer;
  final bool footerAlarm;
  final VoidCallback? onPrimary;
  final VoidCallback? onSecondary;

  /// Touch feedback for the held primary (its ticks and its confirm); none without it.
  final SbHapticCallback? onHaptic;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    // In the warning card the risk is a tag on the command, not a word of the why.
    final why = [if (!warn) ?risk, ...reasons];
    // The terminal's well and text, in the theme's flavour as the terminal is.
    final term = SbTermPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: warn ? c.warning.withValues(alpha: 0.12) : c.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: warn ? Border.all(color: c.warning.withValues(alpha: 0.35)) : Border.all(color: c.separator),
      ),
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
                  question, // sans 15/20 · 600; in the warning card 13.5 · 700 in amber
                  style: warn
                      ? SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, fontWeight: FontWeight.w700, color: c.warning)
                      : SbTheme.sans(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w600, color: c.text),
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
          if (command != null && warn)
            // .rc-cmd: the action, exactly, on the terminal's well; the risk as a red tag at its end.
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Color.alphaBlend(c.sunken, c.background),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      command!,
                      key: const Key('decision-command'),
                      style: SbTheme.mono(fontSize: 12, height: 17 / 12, color: term.fg),
                    ),
                  ),
                  if (risk != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: c.dangerBg, borderRadius: BorderRadius.circular(5)),
                      child: Text(
                        risk!.toUpperCase(),
                        key: const Key('decision-risk'),
                        style: SbTheme.sans(fontSize: 10, fontWeight: FontWeight.w700, color: c.danger),
                      ),
                    ),
                  ],
                ],
              ),
            )
          else if (command != null)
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
                  if (risk != null && !warn)
                    TextSpan(
                      text: risk,
                      style: TextStyle(color: c.danger),
                    ),
                  for (final (i, r) in reasons.indexed)
                    TextSpan(text: (i == 0 && (risk == null || warn) ? '' : ' · ') + r),
                ],
              ),
            ),
          if (body != null) Padding(padding: const EdgeInsets.only(top: 12), child: body),
          if (primaryLabel != null || secondaryLabel != null) ...[
            SizedBox(height: warn ? 12 : 16),
            Row(
              children: [
                if (primaryLabel != null)
                  Expanded(
                    child: primaryHoldHint == null
                        ? _Button(
                            key: const Key('decision-primary'),
                            label: primaryLabel!,
                            background: c.accentStrong,
                            foreground: c.onAccentStrong,
                            onPressed: onPrimary,
                          )
                        : SbHoldButton(
                            key: const Key('decision-primary'),
                            label: primaryLabel!,
                            hint: primaryHoldHint!,
                            // .btn-hold: an accented card that fills while held, clearly primary over Deny.
                            background: warn ? c.accentBg : c.accentStrong,
                            foreground: warn ? c.text : c.onAccentStrong,
                            fillColor: warn ? c.accent.withValues(alpha: 0.65) : null,
                            borderColor: warn ? c.accent.withValues(alpha: 0.45) : null,
                            onConfirmed: onPrimary,
                            onTapHint: onPrimaryTapHint,
                            onHaptic: onHaptic,
                          ),
                  ),
                if (primaryLabel != null && secondaryLabel != null) const SizedBox(width: 8),
                if (secondaryLabel != null)
                  Expanded(
                    child: _Button(
                      key: const Key('decision-secondary'),
                      label: secondaryLabel!,
                      background: warn ? c.surface : c.quiet,
                      foreground: warn ? c.textMuted : c.text,
                      onPressed: onSecondary,
                    ),
                  ),
              ],
            ),
          ],
          ?after,
          if (footer != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                footer!, // mono 11/16: a line of state, not prose
                key: const Key('decision-footer'),
                style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: footerAlarm ? c.danger : c.textDim),
              ),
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
