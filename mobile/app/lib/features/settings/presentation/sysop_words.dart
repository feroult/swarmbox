import '../../../core/l10n/generated/app_localizations.dart';
import '../domain/sysop_settings.dart';

/// Settings › Sysop's pushed lists.
enum SysopChoiceKind { brain, model, countdown, summaries }

String sysopChoiceTitle(AppLocalizations l10n, SysopChoiceKind kind) => switch (kind) {
  SysopChoiceKind.brain => l10n.sysopBrain,
  SysopChoiceKind.model => l10n.sysopModel,
  SysopChoiceKind.countdown => l10n.sysopCountdown,
  SysopChoiceKind.summaries => l10n.sysopSummaries,
};

String sysopChoiceFoot(AppLocalizations l10n, SysopChoiceKind kind) => switch (kind) {
  SysopChoiceKind.brain => l10n.sysopBrainFoot,
  SysopChoiceKind.model => l10n.sysopModelFoot,
  SysopChoiceKind.countdown => l10n.sysopCountdownFoot,
  SysopChoiceKind.summaries => l10n.sysopSummariesFoot,
};

/// A brain's name: Automatic, an agent the box knows by its product's name, or the box's own word for it.
String brainName(AppLocalizations l10n, String brain) => switch (brain) {
  autoChoice => l10n.sysopAutomatic,
  customBrain => l10n.sysopBrainCustom,
  'claude' => 'Claude',
  'codex' => 'Codex',
  'opencode' => 'OpenCode',
  'antigravity' => 'Antigravity',
  'local' => l10n.sysopBrainLocal,
  _ => brain,
};

String? brainDetail(AppLocalizations l10n, String brain) => brain == autoChoice ? l10n.sysopBrainAutoDetail : null;

String modelName(AppLocalizations l10n, String model) => model == autoChoice ? l10n.sysopAutomatic : model;

/// "4 s", or "At once" for 0; a fraction the box holds keeps its decimal.
String countdownName(AppLocalizations l10n, num seconds) {
  if (seconds == 0) return l10n.sysopCountdownNone;
  final whole = seconds == seconds.roundToDouble();
  return l10n.sysopCountdownSeconds(whole ? seconds.round().toString() : seconds.toStringAsFixed(1));
}

String countdownMeaning(AppLocalizations l10n, int seconds) => switch (seconds) {
  0 => l10n.sysopCountdown0,
  2 => l10n.sysopCountdown2,
  4 => l10n.sysopCountdown4,
  8 => l10n.sysopCountdown8,
  _ => l10n.sysopCountdown15,
};

String summariesName(AppLocalizations l10n, SummariesChoice m) => switch (m) {
  SummariesChoice.auto => l10n.sysopAutomatic,
  SummariesChoice.always => l10n.sysopSummariesAlways,
  SummariesChoice.never => l10n.sysopSummariesNever,
};

String summariesMeaning(AppLocalizations l10n, SummariesChoice m) => switch (m) {
  SummariesChoice.auto => l10n.sysopSummariesAutoDetail,
  SummariesChoice.always => l10n.sysopSummariesAlwaysDetail,
  SummariesChoice.never => l10n.sysopSummariesNeverDetail,
};
