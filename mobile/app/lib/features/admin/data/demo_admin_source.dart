import 'dart:async';

import '../../../core/connection/box_link.dart' show LinkRefusal;
import '../domain/admin.dart';
import 'admin_source.dart';

/// The demo box's administration, in memory: a stack waiting for trust, packages to search and add, addons, two local
/// models (one loaded), and jobs that walk through their phases one [step] at a time, so every sheet can be seen. A
/// restart calls [onRestart], which drops the demo link and brings it back.
class DemoAdminSource implements AdminSource {
  /// [empty]: a box with no projects (the empty demo), so no stack waits for trust.
  DemoAdminSource({this.step = const Duration(seconds: 3), this.onRestart, bool empty = false}) {
    if (empty) _projects.clear();
  }

  final Duration step;
  final void Function()? onRestart;

  final _jobs = <AdminJob>[];
  final _timers = <String, Timer>{};
  var _next = 1;

  final _projects = <StackProject>[
    const StackProject(path: '~/shop/mobile', recipe: 'Flutter'),
    const StackProject(path: '~/shop-api', recipe: 'Go', trusted: true, built: true, agentActive: true),
    const StackProject(path: '~/swarmbox/box', recipe: 'Python', trusted: true),
  ];
  var _reclaimable = 1073741824;

  final _installed = <AdminPackage>[
    const AdminPackage(name: 'gh', version: '2.83.1', description: 'GitHub CLI tool', installed: true),
    const AdminPackage(
      name: 'jq',
      version: '1.8.2',
      description: 'Lightweight command-line JSON processor',
      installed: true,
    ),
    const AdminPackage(
      name: 'ripgrep',
      version: '14.1.1',
      description: 'Fast line-oriented search program',
      installed: true,
    ),
  ];

  static const _index = <AdminPackage>[
    AdminPackage(name: 'google-cloud-sdk', version: '512.0.0', description: 'CLI for the Google Cloud Platform'),
    AdminPackage(name: 'awscli2', version: '2.31.4', description: 'Unified tool to manage your AWS services'),
    AdminPackage(name: 'kubectl', version: '1.34.2', description: 'Kubernetes CLI'),
    AdminPackage(name: 'terraform', version: '1.14.0', description: 'Infrastructure as code tool'),
    AdminPackage(
      name: 'postgresql_17',
      version: '17.6',
      description: 'A powerful, open source object-relational database',
    ),
    AdminPackage(name: 'redis', version: '8.2.1', description: 'An open source, advanced key-value store'),
    AdminPackage(
      name: 'ffmpeg',
      version: '8.0',
      description: 'A complete solution to record, convert and stream audio and video',
    ),
    AdminPackage(
      name: 'imagemagick',
      version: '7.1.2',
      description: 'Software suite to create, edit and compose images',
    ),
    AdminPackage(name: 'htop', version: '3.4.1', description: 'An interactive process viewer'),
    AdminPackage(name: 'fd', version: '10.3.0', description: 'A simple, fast alternative to find'),
    AdminPackage(
      name: 'bat',
      version: '0.26.0',
      description: 'A cat clone with syntax highlighting and Git integration',
    ),
    AdminPackage(name: 'gh', version: '2.83.1', description: 'GitHub CLI tool'),
    AdminPackage(name: 'jq', version: '1.8.2', description: 'Lightweight command-line JSON processor'),
    AdminPackage(name: 'ripgrep', version: '14.1.1', description: 'Fast line-oriented search program'),
    AdminPackage(name: 'yq-go', version: '4.48.1', description: 'Portable command-line YAML processor'),
    AdminPackage(name: 'sqlite', version: '3.50.4', description: 'A self-contained, serverless SQL database engine'),
  ];

  final _addons = <AdminAddon>[
    const AdminAddon(name: 'claude', description: 'Claude Code', installed: true, version: '2.1.332', isAgent: true),
    const AdminAddon(name: 'codex', description: 'Codex CLI', installed: true, version: '0.71.0', isAgent: true),
    const AdminAddon(name: 'opencode', description: 'OpenCode', isAgent: true),
    const AdminAddon(name: 'antigravity', description: 'Antigravity', isAgent: true),
    const AdminAddon(
      name: 'voice',
      description: 'Speech to text on the box',
      installed: true,
      version: '0.4.0',
      restartsService: true,
    ),
    const AdminAddon(
      name: 'local-models',
      description: 'Local GGUF models',
      installed: true,
      version: '0.3.2',
      restartsService: true,
    ),
  ];

  final _models = <LocalModel>[
    const LocalModel(id: 'qwen3-4b', sizeBytes: 2684354560, needMb: 7689, downloaded: true),
    const LocalModel(
      id: 'qwen3-8b',
      sizeBytes: 5368709120,
      needMb: 10102,
      downloaded: true,
      loaded: true,
      isDefault: true,
    ),
  ];
  static const _gpuTotalMb = 16303;

  static const _modelIndex = <ModelHit>[
    ModelHit(
      repo: 'Qwen/Qwen3-8B-GGUF',
      ref: 'https://huggingface.co/Qwen/Qwen3-8B-GGUF/blob/main/Qwen3-8B-Q4_K_M.gguf',
      sizeBytes: 5368709120,
      needMb: 10102,
    ),
    ModelHit(
      repo: 'Qwen/Qwen3-14B-GGUF',
      ref: 'https://huggingface.co/Qwen/Qwen3-14B-GGUF/blob/main/Qwen3-14B-Q4_K_M.gguf',
      sizeBytes: 9663676416,
      needMb: 13900,
    ),
    ModelHit(
      repo: 'Qwen/Qwen3-32B-GGUF',
      ref: 'https://huggingface.co/Qwen/Qwen3-32B-GGUF/blob/main/Qwen3-32B-Q4_K_M.gguf',
      sizeBytes: 21474836480,
      needMb: 24500,
    ),
    ModelHit(
      repo: 'google/gemma-3-12b-it-GGUF',
      ref: 'https://huggingface.co/google/gemma-3-12b-it-GGUF/blob/main/gemma-3-12b-it-Q4_K_M.gguf',
      sizeBytes: 7730941132,
      needMb: 12100,
    ),
    ModelHit(
      repo: 'bartowski/Llama-3.2-3B-Instruct-GGUF',
      ref: 'https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/blob/main/Llama-3.2-3B-Instruct-Q4_K_M.gguf',
      sizeBytes: 2019377152,
      needMb: 5200,
    ),
  ];

  int get _freeMb =>
      _gpuTotalMb - _models.where((m) => m.loaded).fold<int>(0, (sum, m) => sum + (m.needMb ?? 0)) + 2800;

  /// Stops every job's timer (the demo link closed).
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
  }

  // ---- jobs ----

  @override
  Future<List<AdminJob>> jobs() async => [..._jobs.where((j) => j.running), ..._jobs.reversed.where((j) => !j.running)];

  @override
  Future<AdminJob> job(String id) async =>
      _jobs.where((j) => j.id == id).firstOrNull ?? (throw const LinkRefusal('job_lost', 'no such job'));

  @override
  Future<AdminJob> cancelJob(String id) async {
    final job = await this.job(id);
    if (!job.running || !job.cancellable) throw const LinkRefusal('job_not_cancellable', 'it cannot be cancelled');
    _timers.remove(id)?.cancel();
    final phases = [
      for (final p in job.phases)
        AdminPhase(p.name, p.state == AdminPhaseState.running ? AdminPhaseState.failed : p.state),
    ];
    return _put(
      job.copyWith(
        state: AdminJobState.cancelled,
        cancellable: false,
        phases: phases,
        message: 'cancelled: nothing was changed',
        error: 'job_cancelled',
        logTail: '${job.logTail}cancelled: nothing was changed\n',
      ),
    );
  }

  AdminJob _put(AdminJob job) {
    final i = _jobs.indexWhere((j) => j.id == job.id);
    if (i < 0) {
      _jobs.add(job);
    } else {
      _jobs[i] = job;
    }
    return job;
  }

  /// Starts a job through [phases], each with its log line, then runs [effect] and ends with [done].
  AdminJob _start(
    AdminJobKind kind,
    String? target,
    List<(String, String)> phases, {
    required String done,
    void Function()? effect,
    bool cancellable = false,
  }) {
    if (_jobs.any((j) => j.running && j.kind == kind && j.target == target)) {
      throw const LinkRefusal('job_busy', 'the same job runs already');
    }
    final id = 'demo-job-${_next++}';
    var job = _put(
      AdminJob(
        id: id,
        kind: kind,
        target: target,
        state: AdminJobState.running,
        cancellable: cancellable,
        phases: [
          for (final (i, (name, _)) in phases.indexed)
            AdminPhase(name, i == 0 ? AdminPhaseState.running : AdminPhaseState.pending),
        ],
        progress: phases.first.$2,
        logTail: '${phases.first.$2}\n',
      ),
    );
    var at = 0;
    _timers[id] = Timer.periodic(step, (timer) {
      at++;
      job = _jobs.firstWhere((j) => j.id == id);
      if (at >= phases.length) {
        timer.cancel();
        _timers.remove(id);
        effect?.call();
        _put(
          job.copyWith(
            state: AdminJobState.ok,
            cancellable: false,
            phases: [for (final p in job.phases) AdminPhase(p.name, AdminPhaseState.ok)],
            progress: done,
            message: done,
            logTail: '${job.logTail}$done\n',
          ),
        );
        return;
      }
      final line = phases[at].$2;
      _put(
        job.copyWith(
          phases: [
            for (final (i, p) in job.phases.indexed)
              AdminPhase(
                p.name,
                i < at
                    ? AdminPhaseState.ok
                    : i == at
                    ? AdminPhaseState.running
                    : AdminPhaseState.pending,
              ),
          ],
          progress: line,
          logTail: '${job.logTail}$line\n',
        ),
      );
    });
    return job;
  }

  /// A quick write: a job that has already ended.
  AdminJob _instant(AdminJobKind kind, String target, String done, void Function() effect) {
    effect();
    return _put(
      AdminJob(
        id: 'demo-job-${_next++}',
        kind: kind,
        target: target,
        state: AdminJobState.ok,
        progress: done,
        message: done,
        logTail: '$done\n',
      ),
    );
  }

  @override
  Future<void> restart() async {
    final cb = onRestart;
    // It answers first, then goes (as the box does), so the app sees the drop.
    if (cb != null) Timer(const Duration(milliseconds: 300), cb);
  }

  // ---- stacks ----

  @override
  Future<StacksInfo> stacks() async => StacksInfo(
    available: true,
    projects: List.unmodifiable(_projects),
    storeUsedBytes: 4294967296,
    storeFreeBytes: 18253611008,
    reclaimableBytes: _reclaimable,
  );

  @override
  Future<AdminJob> stackProject(String path, StackAction action) async {
    final i = _projects.indexWhere((p) => p.path == path);
    if (i < 0) throw const LinkRefusal('unknown_project', 'no such project');
    final trust = action == StackAction.trust;
    return _start(
      trust ? AdminJobKind.stackTrust : AdminJobKind.stackBuild,
      path,
      [
        if (trust) ('trust', 'direnv: allowing $path/.envrc'),
        ('evaluate', 'evaluating devenv.nix…'),
        ('building', "copying path '/nix/store/…-flutter-3.50.0' from cache.nixos.org"),
        ('ready', 'devenv: environment ready'),
      ],
      done: '$path is ready',
      effect: () => _projects[i] = _projects[i].copyWith(trusted: true, built: true),
      cancellable: true,
    );
  }

  @override
  Future<AdminJob> stackGc({required bool confirm}) async {
    if (!confirm) throw const LinkRefusal('confirm_required', 'freeing space needs confirm');
    return _start(
      AdminJobKind.stackGc,
      null,
      [('collect', 'finding store paths no stack uses…'), ('delete', 'deleting 1,284 store paths')],
      done: 'freed 1.0 GiB',
      effect: () => _reclaimable = 0,
    );
  }

  // ---- packages ----

  @override
  Future<PackagesInfo> packages() async => PackagesInfo(available: true, installed: List.unmodifiable(_installed));

  @override
  Future<List<AdminPackage>> searchPackages(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final names = {for (final p in _installed) p.name};
    return [
      for (final p in _index)
        if (p.name.contains(q) || (p.description ?? '').toLowerCase().contains(q))
          AdminPackage(name: p.name, version: p.version, description: p.description, installed: names.contains(p.name)),
    ];
  }

  @override
  Future<AdminJob> package(String name, {required bool add}) async {
    final known =
        _index.where((p) => p.name == name).firstOrNull ?? _installed.where((p) => p.name == name).firstOrNull;
    if (known == null) throw const LinkRefusal('unknown_package', 'no such package');
    return _start(
      add ? AdminJobKind.packageAdd : AdminJobKind.packageRemove,
      name,
      add
          ? [
              ('resolve', 'resolving nixpkgs#$name…'),
              ('download', "copying path '/nix/store/…-$name-${known.version}' from cache.nixos.org"),
              ('link', 'linking $name into the box profile'),
            ]
          : [('unlink', 'removing $name from the box profile')],
      done: add ? '$name is installed' : '$name is removed',
      effect: () {
        _installed.removeWhere((p) => p.name == name);
        if (add) {
          _installed
            ..add(AdminPackage(name: name, version: known.version, description: known.description, installed: true))
            ..sort((a, b) => a.name.compareTo(b.name));
        }
      },
      cancellable: add,
    );
  }

  // ---- addons ----

  @override
  Future<List<AdminAddon>> addons() async => List.unmodifiable(_addons);

  @override
  Future<AdminJob> addon(String name, {required bool enable}) async {
    final i = _addons.indexWhere((a) => a.name == name);
    if (i < 0) throw const LinkRefusal('unknown_addon', 'no such addon');
    return _start(
      enable ? AdminJobKind.addonEnable : AdminJobKind.addonDisable,
      name,
      [
        (enable ? 'install' : 'remove', enable ? 'installing the $name addon…' : 'removing the $name addon…'),
        if (_addons[i].restartsService) ('restart', 'restarting the box service'),
      ],
      done: enable ? '$name is on' : '$name is off',
      effect: () => _addons[i] = _addons[i].copyWith(installed: enable, version: enable ? '1.0.0' : null),
    );
  }

  // ---- local models ----

  @override
  Future<ModelsInfo> models() async =>
      ModelsInfo(available: true, models: List.unmodifiable(_models), gpu: true, freeMb: _freeMb, totalMb: _gpuTotalMb);

  @override
  Future<AdminJob> model(String id, ModelAction action, {bool confirm = false}) async {
    final i = _models.indexWhere((m) => m.id == id);
    if (i < 0) throw const LinkRefusal('unknown_model', 'no such model');
    switch (action) {
      case ModelAction.load:
        return _start(
          AdminJobKind.modelLoad,
          id,
          [('unload', 'stopping the model server'), ('load', 'loading $id into the GPU…')],
          done: '$id is loaded',
          effect: () {
            for (final (j, m) in _models.indexed) {
              _models[j] = m.copyWith(loaded: j == i);
            }
          },
        );
      case ModelAction.unload:
        return _instant(
          AdminJobKind.modelUnload,
          id,
          '$id is unloaded',
          () => _models[i] = _models[i].copyWith(loaded: false),
        );
      case ModelAction.makeDefault:
        return _instant(AdminJobKind.modelDefault, id, '$id is the default', () {
          for (final (j, m) in _models.indexed) {
            _models[j] = m.copyWith(isDefault: j == i);
          }
        });
      case ModelAction.remove:
        if (!confirm) throw const LinkRefusal('confirm_required', 'removing a model needs confirm');
        return _start(
          AdminJobKind.modelRemove,
          id,
          [('remove', 'deleting $id.gguf')],
          done: '$id is removed',
          effect: () => _models.removeWhere((m) => m.id == id),
        );
    }
  }

  @override
  Future<List<ModelHit>> searchModels(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    // What fits is what the GPU holds once loaded in place of the model there now (the box's own check).
    const room = _gpuTotalMb - 1500;
    return [
      for (final h in _modelIndex)
        if (h.repo.toLowerCase().contains(q))
          ModelHit(repo: h.repo, ref: h.ref, sizeBytes: h.sizeBytes, needMb: h.needMb, fits: (h.needMb ?? 0) <= room),
    ];
  }

  @override
  Future<AdminJob> addModel(String ref, {String? name}) async {
    final hit = _modelIndex.where((h) => h.ref == ref).firstOrNull;
    if (hit == null) throw const LinkRefusal('bad_model_ref', 'no such model file');
    final id = name ?? hit.file.replaceAll(RegExp(r'\.gguf$'), '').toLowerCase();
    return _start(
      AdminJobKind.modelAdd,
      id,
      [
        ('verify', 'checking ${hit.file} on Hugging Face'),
        ('download', 'downloading ${hit.file}…'),
        ('catalogue', 'adding $id to the catalogue'),
      ],
      done: '$id is downloaded',
      effect: () => _models.add(LocalModel(id: id, sizeBytes: hit.sizeBytes, needMb: hit.needMb, downloaded: true)),
      cancellable: true,
    );
  }
}
