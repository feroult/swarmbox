/// A tip shown once, in context, where it helps: a banner in the flow, never a tooltip.
enum Tip {
  /// Home's first agent: hold an agent to point the sysop at it.
  holdToPoint,

  /// The first held approval: press and hold to allow.
  holdToAllow,
}

/// What this device has seen of the onboarding: the welcome pager and the tips. Nothing is shown before it is read.
final class OnboardingState {
  const OnboardingState({required this.loaded, this.welcomeSeen = false, this.seenTips = const {}});

  /// Still reading what this device keeps: show neither the welcome nor a tip yet.
  static const loading = OnboardingState(loaded: false);

  /// Everything seen (a returning person, or the tests' default).
  static const done = OnboardingState(loaded: true, welcomeSeen: true, seenTips: {...Tip.values});

  final bool loaded;
  final bool welcomeSeen;
  final Set<Tip> seenTips;

  /// Whether [tip] should show now.
  bool due(Tip tip) => loaded && !seenTips.contains(tip);

  OnboardingState copyWith({bool? welcomeSeen, Set<Tip>? seenTips}) => OnboardingState(
    loaded: loaded,
    welcomeSeen: welcomeSeen ?? this.welcomeSeen,
    seenTips: seenTips ?? this.seenTips,
  );
}

/// The kept form of [tips]: their names, comma-separated, in a stable order.
String encodeTips(Set<Tip> tips) => [
  for (final t in Tip.values)
    if (tips.contains(t)) t.name,
].join(',');

/// The tips named in [raw] (unknown names are ignored: a later app's tips).
Set<Tip> decodeTips(String? raw) {
  if (raw == null || raw.isEmpty) return const {};
  final byName = Tip.values.asNameMap();
  return {for (final name in raw.split(',')) ?byName[name.trim()]};
}
