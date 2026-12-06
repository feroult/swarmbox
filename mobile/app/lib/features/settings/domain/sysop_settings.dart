/// How the sysop sums up its tabs (m-v1 1.14 `summaries`).
enum SummariesChoice { auto, always, never }

/// The sysop's settings of m-v1 1.14 beyond its autonomy, as `meta.sysop` says them, and whether this phone changes
/// them. A value the box does not say is null.
final class SysopSettings {
  const SysopSettings({
    this.brain,
    this.model,
    this.countdown,
    this.autoname,
    this.autocontext,
    this.summaries,
    this.brains = const [],
    this.models = const [],
    this.editable = false,
  });

  /// `auto`, an installed agent's name, or `custom` (a command template set on the box, which the phone cannot choose).
  final String? brain;

  /// `auto` or a model the box offers.
  final String? model;

  /// Seconds the sysop counts down before it acts (the box may hold a fraction).
  final num? countdown;
  final bool? autoname;
  final bool? autocontext;
  final SummariesChoice? summaries;

  /// What the box offers, `auto` first.
  final List<String> brains;
  final List<String> models;

  /// Whether this phone can change them (a box of 1.14 or later that serves the sysop), else they are shown only.
  final bool editable;
}

/// The countdowns Settings offers, in seconds.
const countdownChoices = [0, 2, 4, 8, 15];

/// The automatic choice, in the brains and models the box offers.
const autoChoice = 'auto';

/// A brain set as a command template on the box.
const customBrain = 'custom';
