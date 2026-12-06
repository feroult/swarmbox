/// A language of the box (the agents' or the Studio's): [auto] follows the interface (for the agents) or each device
/// (for the Studio).
enum BoxLanguage { auto, english, portuguese }

/// Where a new session in a repository works: ask each time, in a new worktree, or in the same folder.
enum NewSessionPlace { ask, worktree, sameFolder }

/// One of the box settings a phone changes, each a pushed selection list (Settings › This box).
enum BoxSettingKind { agentLanguage, uiLanguage, defaultAgent, newSessions }

/// An agent installed in the box, a choice of the default agent.
class BoxAgentChoice {
  const BoxAgentChoice({required this.id, required this.name});

  final String id;

  /// What the Studio calls it (Claude Code).
  final String name;
}

/// Settings › This box: the box's settings that matter on a phone, and read-only facts about it (each null when the
/// box cannot tell).
class BoxSettingsInfo {
  const BoxSettingsInfo({
    required this.agentLanguage,
    required this.uiLanguage,
    required this.defaultAgent,
    required this.agents,
    required this.newSessions,
    required this.version,
    this.commit,
    this.image,
    this.voiceModel,
    this.packages,
    this.localModels,
    this.addons,
  });

  final BoxLanguage? agentLanguage;
  final BoxLanguage? uiLanguage;

  /// The id of the agent a new session starts with; null when none is installed.
  final String? defaultAgent;
  final List<BoxAgentChoice> agents;
  final NewSessionPlace? newSessions;
  final String version;
  final String? commit;
  final String? image;
  final String? voiceModel;
  final int? packages;
  final int? localModels;
  final int? addons;

  /// The default agent's name, or its id when the list does not have it.
  String? get defaultAgentName {
    final id = defaultAgent;
    if (id == null) return null;
    for (final a in agents) {
      if (a.id == id) return a.name;
    }
    return id;
  }
}
