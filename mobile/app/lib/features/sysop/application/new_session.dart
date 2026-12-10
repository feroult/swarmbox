import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/storage/local_cache.dart';
import '../../files/application/folder_browser.dart';
import '../../settings/application/box_settings.dart';
import '../../settings/domain/box_settings_info.dart';
import 'commands.dart';

/// The kinds a New session starts, in the order the Agent list shows them: the agents, then the shell.
const newSessionAgentKinds = ['claude', 'codex', 'agy', 'opencode'];

/// What a New session remembers of this device's last one, per box: the kind, the place, the worktree switch (with the
/// box's setting it was chosen under: when the box's setting changes, its new default wins), and the last places.
@immutable
final class NewSessionMemory {
  const NewSessionMemory({this.kind, this.cwd, this.worktree, this.worktreeUnder, this.recent = const []});

  final String? kind;
  final String? cwd;
  final bool? worktree;

  /// The box's setting (`ask`, `worktree`, `sameFolder`, or `none`) when [worktree] was chosen.
  final String? worktreeUnder;

  /// The places used last, newest first, at most [recentMax].
  final List<String> recent;

  static const recentMax = 5;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'cwd': cwd,
    'worktree': worktree,
    'worktree_under': worktreeUnder,
    'recent': recent,
  };

  static NewSessionMemory fromJson(Object? json) {
    if (json is! Map) return const NewSessionMemory();
    String? text(Object? v) => v is String && v.isNotEmpty ? v : null;
    final recent = json['recent'];
    return NewSessionMemory(
      kind: text(json['kind']),
      cwd: text(json['cwd']),
      worktree: json['worktree'] is bool ? json['worktree'] as bool : null,
      worktreeUnder: text(json['worktree_under']),
      recent: recent is List ? [for (final r in recent.take(recentMax)) ?text(r)] : const [],
    );
  }
}

/// Where the New session memory of [boxId] is kept on this device.
String newSessionMemoryKey(String boxId) => 'swarmbox.new_session.$boxId.v1';

/// This device's memory of the last New session on the linked box (empty without one, or before it was read).
final newSessionMemoryProvider = AsyncNotifierProvider<NewSessionMemoryNotifier, NewSessionMemory>(
  NewSessionMemoryNotifier.new,
);

class NewSessionMemoryNotifier extends AsyncNotifier<NewSessionMemory> {
  String? _boxId;

  @override
  Future<NewSessionMemory> build() async {
    _boxId = ref.watch(boxLinkProvider)?.meta.boxId;
    final id = _boxId;
    if (id == null) return const NewSessionMemory();
    final raw = await ref.read(localCacheStoreProvider).read(newSessionMemoryKey(id));
    if (raw == null) return const NewSessionMemory();
    try {
      return NewSessionMemory.fromJson(jsonDecode(raw));
    } on FormatException {
      return const NewSessionMemory();
    }
  }

  /// Keeps what was just started: its kind, its place (first among the recent ones) and the worktree switch.
  Future<void> remember({required String kind, required String cwd, bool? worktree, String? worktreeUnder}) async {
    final before = state.value ?? const NewSessionMemory();
    final next = NewSessionMemory(
      kind: kind,
      cwd: cwd,
      worktree: worktree ?? before.worktree,
      worktreeUnder: worktree == null ? before.worktreeUnder : worktreeUnder,
      recent: [cwd, ...before.recent.where((r) => r != cwd)].take(NewSessionMemory.recentMax).toList(),
    );
    state = AsyncData(next);
    final id = _boxId;
    if (id != null) await ref.read(localCacheStoreProvider).write(newSessionMemoryKey(id), jsonEncode(next.toJson()));
  }
}

/// An agent of the Agent list: its kind (`claude`, …, `shell`), the box's name for it when it gave one, and whether
/// the box starts it by default.
typedef NewSessionAgent = ({String kind, String? boxName, bool isDefault});

/// What the box says a New session starts with: its installed agents (the four known when it does not say), its
/// default agent, and where its sessions work by default (null when it does not say).
@immutable
final class NewSessionDefaults {
  const NewSessionDefaults({required this.agents, required this.defaultKind, required this.place});

  final List<NewSessionAgent> agents;
  final String defaultKind;
  final NewSessionPlace? place;

  /// The worktree switch's default: on unless the box says the same folder or to ask.
  bool get worktree => place == null || place == NewSessionPlace.worktree;

  /// [place] as the memory keeps it.
  String get placeName => place?.name ?? 'none';
}

final newSessionDefaultsProvider = Provider<NewSessionDefaults>((ref) {
  final info = ref.watch(boxSettingsProvider).value;
  final installed = info?.agents.map((a) => a.id).where(newSessionAgentKinds.contains).toList() ?? const <String>[];
  final kinds = installed.isEmpty ? newSessionAgentKinds : installed;
  final defaultKind = info?.defaultAgent != null && kinds.contains(info!.defaultAgent)
      ? info.defaultAgent!
      : kinds.first;
  String? nameOf(String id) => info?.agents.where((a) => a.id == id).firstOrNull?.name;
  return NewSessionDefaults(
    agents: [
      for (final k in kinds) (kind: k, boxName: nameOf(k), isDefault: info?.defaultAgent == k),
      (kind: 'shell', boxName: null, isDefault: false),
    ],
    defaultKind: defaultKind,
    place: info?.newSessions,
  );
});

/// Whether the box lists its folders (m-v1 1.9 `files`): the parts of a repository and Another folder… need it.
final newSessionCanBrowseProvider = Provider<bool>(
  (ref) => ref.watch(boxLinkProvider)?.capabilities.contains(BoxCapability.files) ?? false,
);

/// Whether the box makes a new session's folder (m-v1 1.18 `agents.new_folder`); New folder… also browses for where it
/// goes, so it needs `files` too.
final newSessionCanMakeFolderProvider = Provider<bool>((ref) {
  final caps = ref.watch(boxLinkProvider)?.capabilities ?? const <String>{};
  return caps.contains(BoxCapability.agentsNewFolder) && caps.contains(BoxCapability.files);
});

/// The parts of a repository: its folders, without the hidden ones (`.git`, `.worktrees`), by name.
final repoPartsProvider = FutureProvider.autoDispose.family<List<({String name, String path})>, String>((
  ref,
  path,
) async {
  final folder = await ref.watch(folderProvider(path).future);
  final parts = [
    for (final i in folder.items)
      if (i.isFolder && !i.hidden) (name: i.name, path: i.path),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return parts;
});

/// A refusal of the box to start a session, in its own words ([message]) with what it means ([kind]) and its [code].
/// [existingId]: when it said one already works there, the one it means, to open instead.
final class NewSessionRefusal implements Exception {
  const NewSessionRefusal(this.kind, {this.message, this.code, this.collision = false, this.existingId});

  final CommandFailureKind kind;
  final String? message;

  /// The box's code (`folder_exists`, `git_init_failed`…), for the words of the ones the screen knows.
  final String? code;
  final bool collision;
  final String? existingId;

  @override
  String toString() => 'NewSessionRefusal($kind, $message)';
}

/// Starts New sessions: the request to the box (`POST /agents`), the first task, and what the device remembers.
final newSessionStarterProvider = Provider<NewSessionStarter>(NewSessionStarter.new);

class NewSessionStarter {
  NewSessionStarter(this._ref);

  final Ref _ref;

  /// Starts [kind] in [cwd]. [worktreeChoice] is `new`, `same`, or null to let the box decide (it may refuse when
  /// an agent already works there). [newFolderGitInit], when given: [cwd] is a folder the box makes first, with git
  /// init when true (and no worktree). Sends [task] to it when given. Returns the new tab's id; throws a
  /// [NewSessionRefusal].
  Future<String> start({
    required String kind,
    required String cwd,
    String? worktreeChoice,
    String task = '',
    bool? worktree,
    bool? newFolderGitInit,
  }) async {
    final link = _ref.read(boxLinkProvider) ?? (throw const NewSessionRefusal(CommandFailureKind.unreachable));
    final String agentId;
    try {
      final newFolder = newFolderGitInit == null ? null : wire.NewFolderRequest(gitInit: newFolderGitInit);
      agentId = (await link.createAgent(
        kind: kind,
        cwd: cwd,
        worktreeChoice: newFolder == null ? worktreeChoice : null,
        newFolder: newFolder,
      )).agentId;
    } on LinkRefusal catch (r) {
      final collision = r.code == 'worktree_collision';
      throw NewSessionRefusal(
        failureOf(r.code),
        message: r.message.trim().isEmpty ? null : r.message.trim(),
        code: r.code,
        collision: collision,
        existingId: collision ? existingSessionAt(cwd) : null,
      );
    }
    unawaited(
      _ref
          .read(newSessionMemoryProvider.notifier)
          .remember(
            kind: kind,
            cwd: cwd,
            worktree: worktree,
            worktreeUnder: _ref.read(newSessionDefaultsProvider).placeName,
          ),
    );
    if (kind != 'shell' && task.trim().isNotEmpty) {
      await _ref.read(sysopCommandsProvider).send(agentId, input: false, text: task.trim());
    }
    return agentId;
  }

  /// The agent already working in [cwd]'s checkout (not in a worktree of it, not a shell), newest first; null when
  /// none is.
  String? existingSessionAt(String cwd) {
    final snapshot = _ref.read(boxSnapshotProvider).value;
    if (snapshot == null) return null;
    final folder = snapshot.folders.where((f) => _within(cwd, f.path)).firstOrNull;
    final candidates = snapshot.agents.where(
      (a) =>
          a.kind != wire.AgentKind.shell &&
          a.worktree == null &&
          (folder != null ? a.folderId == folder.folderId : _within(a.cwd, cwd)),
    );
    return candidates.lastOrNull?.agentId;
  }

  static bool _within(String path, String root) {
    final r = root.endsWith('/') ? root.substring(0, root.length - 1) : root;
    return path == r || path.startsWith('$r/');
  }
}
