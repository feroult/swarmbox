/// What an agent shows, as the screens need it: plain values, no wire types (the screens never see the protocol:
/// 02-project-structure).
enum AgentStatus { idle, working, blocked, done, error, unknown }

/// One tab of the box, for a tile or a row.
final class AgentCard {
  const AgentCard({
    required this.agentId,
    required this.index,
    required this.title,
    required this.sprite,
    required this.kindName,
    required this.isShell,
    required this.status,
    this.progress,
    this.message,
    this.branch,
  });

  final String agentId;

  /// The tab's position, from 1.
  final int index;
  final String title;

  /// The sprite's id (claude, agy, shell, …).
  final String sprite;

  /// The agent's name as the box calls it (claude, agy), for a screen reader and a tag.
  final String kindName;
  final bool isShell;
  final AgentStatus status;
  final int? progress;
  final String? message;
  final String? branch;

  /// Working or blocked: what "2 busy" counts (shells excluded by the caller).
  bool get isBusy => status == AgentStatus.working || status == AgentStatus.blocked;

  @override
  bool operator ==(Object other) =>
      other is AgentCard &&
      other.agentId == agentId &&
      other.index == index &&
      other.title == title &&
      other.sprite == sprite &&
      other.status == status &&
      other.progress == progress &&
      other.message == message &&
      other.branch == branch;

  @override
  int get hashCode => Object.hash(agentId, index, title, sprite, status, progress, message, branch);
}
