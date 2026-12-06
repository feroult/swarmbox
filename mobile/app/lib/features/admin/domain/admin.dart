import 'package:flutter/foundation.dart';

// Box administration as the app shows it (mobile plan M56): the shapes of m-v1 1.11's `box.admin` answers (jobs,
// stacks, packages, addons, local models), kept to what the screens need. The data layer turns the wire into these.

/// Where a job is.
enum AdminJobState {
  running,
  ok,
  failed,
  cancelled;

  bool get done => this != running;
}

/// Where one of a job's phases is.
enum AdminPhaseState { pending, running, ok, failed }

/// What a job does (`key` and `action` of the wire's job): the title the sheet and the hub's row give it.
enum AdminJobKind {
  stackTrust,
  stackBuild,
  stackGc,
  packageAdd,
  packageRemove,
  addonEnable,
  addonDisable,
  modelLoad,
  modelUnload,
  modelDefault,
  modelRemove,
  modelAdd,
  restart,
  other,
}

@immutable
final class AdminPhase {
  const AdminPhase(this.name, this.state);

  /// The box's own word for it (`building`, `download`).
  final String name;
  final AdminPhaseState state;
}

/// A long write on the box: it runs there whether the app watches it or not.
@immutable
final class AdminJob {
  const AdminJob({
    required this.id,
    required this.kind,
    required this.state,
    this.target,
    this.cancellable = false,
    this.phases = const [],
    this.progress,
    this.logTail = '',
    this.message,
    this.error,
  });

  final String id;
  final AdminJobKind kind;

  /// What it works on: a project's path, a package, an addon, a model.
  final String? target;
  final AdminJobState state;
  final bool cancellable;
  final List<AdminPhase> phases;

  /// The job's latest line of progress.
  final String? progress;

  /// The end of its log, newest last.
  final String logTail;

  /// Its last word when it ended.
  final String? message;
  final String? error;

  bool get running => state == AdminJobState.running;

  /// How far it is, 0 to 1, by its finished phases; null when it has none to count.
  double? get fraction {
    if (phases.isEmpty) return null;
    final ok = phases.where((p) => p.state == AdminPhaseState.ok).length;
    return ok / phases.length;
  }

  AdminJob copyWith({
    AdminJobState? state,
    bool? cancellable,
    List<AdminPhase>? phases,
    String? progress,
    String? logTail,
    String? message,
    String? error,
  }) => AdminJob(
    id: id,
    kind: kind,
    target: target,
    state: state ?? this.state,
    cancellable: cancellable ?? this.cancellable,
    phases: phases ?? this.phases,
    progress: progress ?? this.progress,
    logTail: logTail ?? this.logTail,
    message: message ?? this.message,
    error: error ?? this.error,
  );
}

/// A project with a devenv the box knows.
@immutable
final class StackProject {
  const StackProject({
    required this.path,
    this.recipe,
    this.trusted = false,
    this.built = false,
    this.orphan = false,
    this.agentActive = false,
  });

  /// `~/shop/mobile`.
  final String path;

  /// What it brings (`Flutter`, `Go`).
  final String? recipe;
  final bool trusted;
  final bool built;

  /// Its folder is gone.
  final bool orphan;

  /// An agent works in it now.
  final bool agentActive;

  /// It waits for the person to trust it before it loads (its devenv runs the project's code).
  bool get waitsForTrust => !trusted && !orphan;

  StackProject copyWith({bool? trusted, bool? built}) => StackProject(
    path: path,
    recipe: recipe,
    trusted: trusted ?? this.trusted,
    built: built ?? this.built,
    orphan: orphan,
    agentActive: agentActive,
  );
}

@immutable
final class StacksInfo {
  const StacksInfo({
    required this.available,
    this.projects = const [],
    this.storeUsedBytes,
    this.storeFreeBytes,
    this.reclaimableBytes,
  });

  /// The box has stacks (Nix) at all.
  final bool available;
  final List<StackProject> projects;
  final int? storeUsedBytes;
  final int? storeFreeBytes;

  /// What "Free space" would give back.
  final int? reclaimableBytes;
}

/// A package of the box, installed or found by a search.
@immutable
final class AdminPackage {
  const AdminPackage({required this.name, this.version, this.description, this.installed = false});

  final String name;
  final String? version;
  final String? description;
  final bool installed;
}

@immutable
final class PackagesInfo {
  const PackagesInfo({required this.available, this.installed = const []});

  final bool available;
  final List<AdminPackage> installed;
}

/// An addon of the box: an agent (Claude Code, Codex…) or a service (voice, local models).
@immutable
final class AdminAddon {
  const AdminAddon({
    required this.name,
    this.description,
    this.installed = false,
    this.version,
    this.isAgent = false,
    this.canRemove = true,
    this.restartsService = false,
  });

  final String name;
  final String? description;
  final bool installed;
  final String? version;
  final bool isAgent;

  /// Whether it can be turned off (a required addon cannot).
  final bool canRemove;

  /// Turning it on or off restarts the box's web service for a moment.
  final bool restartsService;

  AdminAddon copyWith({bool? installed, String? version}) => AdminAddon(
    name: name,
    description: description,
    installed: installed ?? this.installed,
    version: version ?? this.version,
    isAgent: isAgent,
    canRemove: canRemove,
    restartsService: restartsService,
  );
}

/// A local model in the box's catalogue.
@immutable
final class LocalModel {
  const LocalModel({
    required this.id,
    this.sizeBytes,
    this.needMb,
    this.downloaded = false,
    this.loaded = false,
    this.isDefault = false,
  });

  final String id;
  final int? sizeBytes;

  /// The memory it needs loaded.
  final int? needMb;
  final bool downloaded;
  final bool loaded;
  final bool isDefault;

  LocalModel copyWith({bool? downloaded, bool? loaded, bool? isDefault}) => LocalModel(
    id: id,
    sizeBytes: sizeBytes,
    needMb: needMb,
    downloaded: downloaded ?? this.downloaded,
    loaded: loaded ?? this.loaded,
    isDefault: isDefault ?? this.isDefault,
  );
}

@immutable
final class ModelsInfo {
  const ModelsInfo({required this.available, this.models = const [], this.gpu = false, this.freeMb, this.totalMb});

  /// The local-models addon is there.
  final bool available;
  final List<LocalModel> models;

  /// It runs on a GPU (else the CPU and memory).
  final bool gpu;

  /// The headroom: memory free and in all, on the GPU or the box.
  final int? freeMb;
  final int? totalMb;

  LocalModel? get loaded => models.where((m) => m.loaded).firstOrNull;
}

/// A model found by a search, with its headroom check.
@immutable
final class ModelHit {
  const ModelHit({required this.repo, required this.ref, this.sizeBytes, this.needMb, this.fits = true});

  /// `Qwen/Qwen3-8B-GGUF`.
  final String repo;

  /// The one `.gguf` file to download.
  final String ref;
  final int? sizeBytes;
  final int? needMb;

  /// It fits in the box's memory.
  final bool fits;

  /// The file's own name, without the folder.
  String get file => ref.split('/').last;
}

/// What can be done to a local model.
enum ModelAction { load, unload, makeDefault, remove }

/// What can be done to a stack project.
enum StackAction { trust, build }

/// Whether this phone can administer its box: [allowed]; [notAllowed] when the box could, but this phone was not
/// given administration at pairing; [absent] when the box (or this app's link to it) has no administration at all.
enum AdminAccess { allowed, notAllowed, absent }
