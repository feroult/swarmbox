import 'package:swarmbox_client/swarmbox_client.dart' show BoxSession;
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart' show LinkRefusal;
import '../../../core/connection/paired_link.dart';
import '../domain/admin.dart';
import 'admin_source.dart';

/// A paired box's administration (m-v1 1.14, `box.admin`), through its session: every write signed with step-up (the
/// screens asked the platform's biometric or PIN first), every destructive one with `confirm: true`, and the box's
/// refusals as [LinkRefusal] with its code (`job_busy`, `scope_denied`, `confirm_required`…).
class BoxAdminSource implements AdminSource {
  BoxAdminSource(this._link);

  final PairedLink _link;
  var _acks = 0;

  Future<T> _call<T>(Future<T> Function(BoxSession s) call) => _link.admin(call);

  // ---- jobs ----

  @override
  Future<List<AdminJob>> jobs() async => [for (final j in (await _call((s) => s.jobs())).jobs) adminJobOf(j)];

  @override
  Future<AdminJob> job(String id) async => adminJobOf(await _call((s) => s.job(id)));

  @override
  Future<AdminJob> cancelJob(String id) async => adminJobOf(await _call((s) => s.cancelJob(id)));

  @override
  Future<void> restart() => _call((s) => s.restartBox());

  // ---- stacks ----

  @override
  Future<StacksInfo> stacks() async {
    final l = await _call((s) => s.stacks());
    return StacksInfo(
      available: l.available,
      projects: [
        for (final p in l.projects)
          StackProject(
            path: p.path,
            recipe: p.recipe,
            trusted: p.trusted,
            built: p.built,
            orphan: p.orphan,
            agentActive: p.agentActive,
          ),
      ],
      storeUsedBytes: l.storeUsedBytes,
      storeFreeBytes: l.storeFreeBytes,
      reclaimableBytes: l.reclaimableBytes,
    );
  }

  @override
  Future<AdminJob> stackProject(String path, StackAction action) async => adminJobOf(
    await _call(
      (s) => s.stackProject(path, switch (action) {
        StackAction.trust => wire.StackProjectAction.trust,
        StackAction.build => wire.StackProjectAction.build,
      }),
    ),
  );

  @override
  Future<AdminJob> stackGc({required bool confirm}) async {
    _confirmed(confirm);
    return adminJobOf(await _call((s) => s.stackGc()));
  }

  // ---- packages ----

  @override
  Future<PackagesInfo> packages() async {
    final l = await _call((s) => s.packages());
    return PackagesInfo(
      available: l.available && l.setUp,
      installed: [
        for (final p in l.packages)
          AdminPackage(name: p.name, version: p.version, description: p.description, installed: true),
      ],
    );
  }

  @override
  Future<List<AdminPackage>> searchPackages(String query) async {
    if (query.trim().isEmpty) return const [];
    return [
      for (final h in (await _call((s) => s.searchPackages(query.trim()))).results)
        AdminPackage(name: h.name, version: h.version, description: h.description, installed: h.installed),
    ];
  }

  @override
  Future<AdminJob> package(String name, {required bool add}) async =>
      adminJobOf(await _call((s) => s.packageAction(name, add ? wire.PackageAction.add : wire.PackageAction.remove)));

  // ---- addons ----

  @override
  Future<List<AdminAddon>> addons() async => [
    for (final a in (await _call((s) => s.addons())).addons)
      AdminAddon(
        name: a.name,
        description: a.description,
        installed: a.installed,
        version: a.version,
        isAgent: a.isAgent,
        canRemove: a.canRemove,
        restartsService: a.restartsService,
      ),
  ];

  @override
  Future<AdminJob> addon(String name, {required bool enable}) async =>
      adminJobOf(await _call((s) => s.addonAction(name, enable ? wire.AddonAction.enable : wire.AddonAction.disable)));

  // ---- local models ----

  @override
  Future<ModelsInfo> models() async {
    final l = await _call((s) => s.models());
    return ModelsInfo(
      available: l.available,
      models: [
        for (final m in l.models)
          LocalModel(
            id: m.id,
            sizeBytes: m.sizeBytes,
            needMb: m.needMb,
            downloaded: m.downloaded,
            loaded: m.loaded,
            isDefault: m.isDefault,
          ),
      ],
      gpu: l.device == 'gpu',
      freeMb: l.gpuFreeMb,
      totalMb: l.gpuTotalMb,
    );
  }

  @override
  Future<AdminJob> model(String id, ModelAction action, {bool confirm = false}) async {
    if (action == ModelAction.remove) _confirmed(confirm);
    final job = await _call(
      (s) => s.modelAction(id, switch (action) {
        ModelAction.load => wire.ModelAction.load,
        ModelAction.unload => wire.ModelAction.unload,
        ModelAction.makeDefault => wire.ModelAction.makeDefault,
        ModelAction.remove => wire.ModelAction.remove,
      }),
    );
    if (job != null) return adminJobOf(job);
    // Done at once (the box's ack): a job that has already ended, as the screens follow every write.
    return AdminJob(
      id: 'ack-${++_acks}',
      kind: switch (action) {
        ModelAction.load => AdminJobKind.modelLoad,
        ModelAction.unload => AdminJobKind.modelUnload,
        ModelAction.makeDefault => AdminJobKind.modelDefault,
        ModelAction.remove => AdminJobKind.modelRemove,
      },
      target: id,
      state: AdminJobState.ok,
    );
  }

  @override
  Future<List<ModelHit>> searchModels(String query) async {
    if (query.trim().isEmpty) return const [];
    return [
      for (final h in (await _call((s) => s.searchModels(query.trim()))).results)
        if (h.ref case final ref?)
          ModelHit(repo: h.repo, ref: ref, sizeBytes: h.sizeBytes, needMb: h.needMb, fits: h.fits ?? true),
    ];
  }

  @override
  Future<AdminJob> addModel(String ref, {String? name}) async =>
      adminJobOf(await _call((s) => s.addModel(ref, name: name)));

  /// A destructive write the screen did not confirm is not sent (the box would refuse it the same way).
  static void _confirmed(bool confirm) {
    if (!confirm) throw const LinkRefusal('confirm_required', 'the person did not confirm it');
  }
}

/// The box's job as the screens show it: what it does from its `key` and `action` (as `jobs.mjs` names them), its
/// state and phases.
AdminJob adminJobOf(wire.AdminJob j) => AdminJob(
  id: j.id,
  kind: _kindOf(j.key, j.action),
  target: j.target ?? (j.key.startsWith('addon:') ? j.key.substring('addon:'.length) : null),
  state: switch (j.state) {
    wire.JobState.running => AdminJobState.running,
    wire.JobState.ok => AdminJobState.ok,
    wire.JobState.cancelled => AdminJobState.cancelled,
    wire.JobState.failed || wire.JobState.unknown => AdminJobState.failed,
  },
  cancellable: j.cancellable,
  phases: [
    for (final p in j.phases)
      AdminPhase(p.name, switch (p.state) {
        wire.JobPhaseState.running => AdminPhaseState.running,
        wire.JobPhaseState.ok => AdminPhaseState.ok,
        wire.JobPhaseState.failed => AdminPhaseState.failed,
        wire.JobPhaseState.pending ||
        wire.JobPhaseState.skipped ||
        wire.JobPhaseState.unknown => AdminPhaseState.pending,
      }),
  ],
  progress: j.progress,
  logTail: j.logTail,
  message: j.message,
  error: j.error,
);

AdminJobKind _kindOf(String key, String action) => switch ((key, action)) {
  ('stacks', 'trust') => AdminJobKind.stackTrust,
  ('stacks', 'build') => AdminJobKind.stackBuild,
  ('stacks', 'gc') => AdminJobKind.stackGc,
  // the packages share the stacks' job (one Nix store); a box may name them apart
  ('stacks' || 'packages', 'add') => AdminJobKind.packageAdd,
  ('stacks' || 'packages', 'remove') => AdminJobKind.packageRemove,
  ('models', 'load') => AdminJobKind.modelLoad,
  ('models', 'unload') => AdminJobKind.modelUnload,
  ('models', 'default') => AdminJobKind.modelDefault,
  ('models', 'remove') => AdminJobKind.modelRemove,
  ('models', 'add') => AdminJobKind.modelAdd,
  ('box', 'restart') => AdminJobKind.restart,
  (final k, 'enable' || 'install') when k.startsWith('addon:') => AdminJobKind.addonEnable,
  (final k, 'disable' || 'remove') when k.startsWith('addon:') => AdminJobKind.addonDisable,
  _ => AdminJobKind.other,
};
