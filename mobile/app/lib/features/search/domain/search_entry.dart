import '../../agents/domain/agent_card.dart';
import '../../agents/domain/sessions.dart';
import '../../files/domain/folder.dart';

/// The sections shown on the native search screen, in display order.
enum SearchSection { recent, agents, shells, parked, repos, files, actions }

/// The built-in app actions reachable through search.
enum SearchActionId { newSession, previews, usage, newConversation, stopSysop }

/// What happens when the user taps a search result.
sealed class SearchTarget {
  const SearchTarget();
}

final class AgentSearchTarget extends SearchTarget {
  const AgentSearchTarget(this.agent);

  final AgentCard agent;
}

final class ShellSearchTarget extends SearchTarget {
  const ShellSearchTarget(this.shell);

  final AgentCard shell;
}

final class ParkedSearchTarget extends SearchTarget {
  const ParkedSearchTarget(this.parked);

  final ParkedRow parked;
}

final class RepoNewAgentTarget extends SearchTarget {
  const RepoNewAgentTarget(this.group);

  final SessionGroup group;
}

/// A file or folder at the top of a repository (`files/list`): the viewer opens a file, Browse a folder.
final class FileSearchTarget extends SearchTarget {
  const FileSearchTarget(this.item);

  final FolderItem item;
}

final class ActionSearchTarget extends SearchTarget {
  const ActionSearchTarget(this.action);

  final SearchActionId action;
}

/// One searchable item on the search screen (agent, shell, parked session, repo, file, or action).
final class SearchEntry {
  const SearchEntry({
    required this.id,
    required this.section,
    required this.title,
    required this.subtitle,
    required this.keywords,
    required this.target,
    this.sprite,
    this.isDestructive = false,
  });

  /// Stable identifier used to remember recent selections.
  final String id;

  final SearchSection section;
  final String title;
  final String subtitle;

  /// Bilingual (English + Portuguese) search keywords, so either language finds the entry.
  final String keywords;

  final SearchTarget target;
  final String? sprite;
  final bool isDestructive;
}
