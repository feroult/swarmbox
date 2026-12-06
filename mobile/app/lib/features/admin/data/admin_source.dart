import '../domain/admin.dart';

/// The box's administration (m-v1 1.11, `box.admin`): what the screens read and the long writes they start. A write
/// answers the job it started (already ended when it was quick). The demo box acts it out ([DemoAdminSource]); a paired
/// box's client takes the same shape once `swarmbox_client` serves 1.11 (mobile plan M54).
///
/// A refusal is thrown as the link's own `LinkRefusal` (`job_busy`, `unknown_project`, …).
abstract interface class AdminSource {
  Future<List<AdminJob>> jobs();
  Future<AdminJob> job(String id);
  Future<AdminJob> cancelJob(String id);

  /// Restarts the box: it answers before it goes, then the link drops and comes back.
  Future<void> restart();

  Future<StacksInfo> stacks();
  Future<AdminJob> stackProject(String path, StackAction action);

  /// Frees the store's space (`swarmbox-stack gc`); destructive, so [confirm] must be true.
  Future<AdminJob> stackGc({required bool confirm});

  Future<PackagesInfo> packages();
  Future<List<AdminPackage>> searchPackages(String query);
  Future<AdminJob> package(String name, {required bool add});

  Future<List<AdminAddon>> addons();
  Future<AdminJob> addon(String name, {required bool enable});

  Future<ModelsInfo> models();

  /// [confirm] must be true for [ModelAction.remove].
  Future<AdminJob> model(String id, ModelAction action, {bool confirm = false});
  Future<List<ModelHit>> searchModels(String query);
  Future<AdminJob> addModel(String ref, {String? name});
}
