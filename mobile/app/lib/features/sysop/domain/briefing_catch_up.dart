/// The catch-up line the sysop's conversation shows from the box's N4 briefing: its headline and what it is about (the
/// items that need the person, the completed ones, the worktrees ready to merge), in that order.
class BriefingCatchUp {
  const BriefingCatchUp({required this.headline, required this.details});

  final String headline;
  final List<String> details;
}
