import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

part 'admin.freezed.dart';
part 'admin.g.dart';

// ---------------------------------------------------------------------------
// Sysop activity (1.14, capability sysop.activity)
// ---------------------------------------------------------------------------

/// `GET /m/v1/sysop/events` (sysop-event-list.schema.json, 1.14).
@freezed
abstract class SysopEventList with _$SysopEventList {
  const factory SysopEventList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    @Default(<SysopEventItem>[]) List<SysopEventItem> events,
    required bool truncated,
  }) = _SysopEventList;

  factory SysopEventList.fromJson(Map<String, Object?> json) => _$SysopEventListFromJson(json);
}

/// One background event recorded by the sysop (1.14).
@freezed
abstract class SysopEventItem with _$SysopEventItem {
  const factory SysopEventItem({
    required String id,
    @JsonKey(unknownEnumValue: SysopEventKind.unknown) required SysopEventKind kind,
    @TimestampConverter() required DateTime ts,
    required String text,
    String? agentId,
    String? repo,
    String? phase,
    @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel? level,
    String? automationId,
    String? error,
    int? tookMs,
  }) = _SysopEventItem;

  factory SysopEventItem.fromJson(Map<String, Object?> json) => _$SysopEventItemFromJson(json);
}

/// `GET /m/v1/sysop/automations` (automation-list.schema.json, 1.14).
@freezed
abstract class AutomationList with _$AutomationList {
  const factory AutomationList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    @Default(<AutomationItem>[]) List<AutomationItem> automations,
  }) = _AutomationList;

  factory AutomationList.fromJson(Map<String, Object?> json) => _$AutomationListFromJson(json);
}

/// One schedule or trigger managed by the sysop (1.14).
@freezed
abstract class AutomationItem with _$AutomationItem {
  const factory AutomationItem({
    required String id,
    @JsonKey(unknownEnumValue: AutomationKind.unknown) required AutomationKind kind,
    @JsonKey(unknownEnumValue: AutomationState.unknown) required AutomationState state,
    required String description,
    required String prompt,
    required int runs,
    @NullableTimestampConverter() DateTime? nextAt,
    @NullableTimestampConverter() DateTime? lastAt,
    @NullableTimestampConverter() DateTime? expiresAt,
    @NullableTimestampConverter() DateTime? endedAt,
    String? agentId,
    String? why,

    /// 1.17: its short name; absent for one without a name.
    @JsonKey(includeIfNull: false) String? name,

    /// 1.17: what it does, in one plain line of the box language.
    @JsonKey(includeIfNull: false) String? about,

    /// 1.17: who paused it; only on a paused one.
    @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown) AutomationPausedBy? pausedBy,

    /// 1.17: how many runs it makes before it ends.
    @JsonKey(includeIfNull: false) int? maxRuns,

    /// 1.17: how many of its runs failed for a reason of the box (they do not count toward [maxRuns]).
    @JsonKey(includeIfNull: false) int? failedRuns,
  }) = _AutomationItem;

  factory AutomationItem.fromJson(Map<String, Object?> json) => _$AutomationItemFromJson(json);
}

/// `POST /m/v1/sysop/automations/{id}` (automation-action-request.schema.json, 1.14).
@freezed
abstract class AutomationActionRequest with _$AutomationActionRequest {
  const factory AutomationActionRequest({
    @JsonKey(unknownEnumValue: AutomationAction.unknown) required AutomationAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  }) = _AutomationActionRequest;

  factory AutomationActionRequest.of(AutomationAction action) =>
      AutomationActionRequest(action: action, confirm: action.destructive ? true : null);

  factory AutomationActionRequest.fromJson(Map<String, Object?> json) => _$AutomationActionRequestFromJson(json);
}

/// `GET /m/v1/sysop/notes` (sysop-note-list.schema.json, 1.14).
@freezed
abstract class SysopNoteList with _$SysopNoteList {
  const factory SysopNoteList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    @Default(<SysopNoteItem>[]) List<SysopNoteItem> notes,
  }) = _SysopNoteList;

  factory SysopNoteList.fromJson(Map<String, Object?> json) => _$SysopNoteListFromJson(json);
}

/// One persistent note kept by the sysop (1.14).
@freezed
abstract class SysopNoteItem with _$SysopNoteItem {
  const factory SysopNoteItem({
    required String name,
    required String preview,
    @TimestampConverter() required DateTime updatedAt,
  }) = _SysopNoteItem;

  factory SysopNoteItem.fromJson(Map<String, Object?> json) => _$SysopNoteItemFromJson(json);
}

/// `DELETE /m/v1/sysop/notes/{name}` (sysop-note-delete-request.schema.json, 1.14): [confirm] is always true.
@freezed
abstract class DeleteSysopNoteRequest with _$DeleteSysopNoteRequest {
  const factory DeleteSysopNoteRequest({@Default(true) bool confirm}) = _DeleteSysopNoteRequest;

  factory DeleteSysopNoteRequest.fromJson(Map<String, Object?> json) => _$DeleteSysopNoteRequestFromJson(json);
}

// ---------------------------------------------------------------------------
// Repository context (1.14, capability repos.context)
// ---------------------------------------------------------------------------

/// `GET /m/v1/repos/{repo}/context` (repo-context.schema.json, 1.14).
@freezed
abstract class RepoContextDetail with _$RepoContextDetail {
  const factory RepoContextDetail({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String repo,
    required String name,
    @JsonKey(unknownEnumValue: RepoContextState.unknown) required RepoContextState state,
    String? text,
    required bool truncated,
    @NullableTimestampConverter() DateTime? writtenAt,
    int? ageSec,
    String? baseCommit,
    String? error,
  }) = _RepoContextDetail;

  factory RepoContextDetail.fromJson(Map<String, Object?> json) => _$RepoContextDetailFromJson(json);
}

// ---------------------------------------------------------------------------
// Uploads (1.14, capability uploads)
// ---------------------------------------------------------------------------

/// `POST /m/v1/uploads`'s answer (upload-result.schema.json, 1.14): a box path ready to pass to `send`.
@freezed
abstract class UploadResult with _$UploadResult {
  const factory UploadResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required String path,
    required String name,
    required int bytes,
    required String mime,
  }) = _UploadResult;

  factory UploadResult.fromJson(Map<String, Object?> json) => _$UploadResultFromJson(json);
}

// ---------------------------------------------------------------------------
// Box administration (1.14, capability box.admin, scope box.admin, step-up always)
// ---------------------------------------------------------------------------

/// One phase inside an [AdminJob] (job.schema.json, 1.14).
@freezed
abstract class JobPhase with _$JobPhase {
  const factory JobPhase({
    required String name,
    @JsonKey(unknownEnumValue: JobPhaseState.unknown) required JobPhaseState state,
  }) = _JobPhase;

  factory JobPhase.fromJson(Map<String, Object?> json) => _$JobPhaseFromJson(json);
}

/// A long-running box administration job (job.schema.json, 1.14).
@freezed
abstract class AdminJob with _$AdminJob {
  const factory AdminJob({
    required String id,
    required String key,
    required String action,
    String? target,
    @JsonKey(unknownEnumValue: JobState.unknown) required JobState state,
    required bool cancellable,
    String? phase,
    @Default(<JobPhase>[]) List<JobPhase> phases,
    String? progress,
    required String logTail,
    String? message,
    String? error,
    @TimestampConverter() required DateTime startedAt,
    @NullableTimestampConverter() DateTime? endedAt,
  }) = _AdminJob;

  factory AdminJob.fromJson(Map<String, Object?> json) => _$AdminJobFromJson(json);
}

/// `GET /m/v1/jobs/{id}`, `POST /m/v1/jobs/{id}/cancel`, and 202 response of long admin writes (job.schema.json, 1.14).
@freezed
abstract class JobResponse with _$JobResponse {
  const factory JobResponse({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required AdminJob job,
  }) = _JobResponse;

  factory JobResponse.fromJson(Map<String, Object?> json) => _$JobResponseFromJson(json);
}

/// `GET /m/v1/jobs` (job-list.schema.json, 1.14).
@freezed
abstract class JobList with _$JobList {
  const factory JobList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    @Default(<AdminJob>[]) List<AdminJob> jobs,
  }) = _JobList;

  factory JobList.fromJson(Map<String, Object?> json) => _$JobListFromJson(json);
}

/// `POST /m/v1/jobs/{id}/cancel` (job-cancel-request.schema.json, 1.14): [confirm] is always true.
@freezed
abstract class CancelJobRequest with _$CancelJobRequest {
  const factory CancelJobRequest({@Default(true) bool confirm}) = _CancelJobRequest;

  factory CancelJobRequest.fromJson(Map<String, Object?> json) => _$CancelJobRequestFromJson(json);
}

/// `POST /m/v1/box/restart` (box-restart-request.schema.json, 1.14): [confirm] is always true.
@freezed
abstract class RestartBoxRequest with _$RestartBoxRequest {
  const factory RestartBoxRequest({@Default(true) bool confirm}) = _RestartBoxRequest;

  factory RestartBoxRequest.fromJson(Map<String, Object?> json) => _$RestartBoxRequestFromJson(json);
}

/// One project known to `swarmbox-stack` (stack-list.schema.json, 1.14).
@freezed
abstract class StackProject with _$StackProject {
  const factory StackProject({
    required String path,
    String? repo,
    String? part,
    String? worktree,
    String? recipe,
    required bool trusted,
    required bool built,
    required bool agentActive,
    required bool orphan,
  }) = _StackProject;

  factory StackProject.fromJson(Map<String, Object?> json) => _$StackProjectFromJson(json);
}

/// `GET /m/v1/stacks` (stack-list.schema.json, 1.14).
@freezed
abstract class StackList with _$StackList {
  const factory StackList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool available,
    @JsonKey(unknownEnumValue: StackState.unknown) required StackState state,
    String? nixVersion,
    int? storeUsedBytes,
    int? storeFreeBytes,
    int? reclaimableBytes,
    @Default(<StackProject>[]) List<StackProject> projects,
    AdminJob? runningJob,
  }) = _StackList;

  factory StackList.fromJson(Map<String, Object?> json) => _$StackListFromJson(json);
}

/// `POST /m/v1/stacks/project` (stack-project-request.schema.json, 1.14).
@freezed
abstract class StackProjectRequest with _$StackProjectRequest {
  const factory StackProjectRequest({
    required String path,
    @JsonKey(unknownEnumValue: StackProjectAction.unknown) required StackProjectAction action,
  }) = _StackProjectRequest;

  factory StackProjectRequest.fromJson(Map<String, Object?> json) => _$StackProjectRequestFromJson(json);
}

/// `POST /m/v1/stacks/gc` (stack-gc-request.schema.json, 1.14): [confirm] is always true.
@freezed
abstract class StackGcRequest with _$StackGcRequest {
  const factory StackGcRequest({@Default(true) bool confirm}) = _StackGcRequest;

  factory StackGcRequest.fromJson(Map<String, Object?> json) => _$StackGcRequestFromJson(json);
}

/// One installed box-wide nixpkgs package (package-list.schema.json, 1.14).
@freezed
abstract class BoxPackage with _$BoxPackage {
  const factory BoxPackage({required String name, String? version, String? description}) = _BoxPackage;

  factory BoxPackage.fromJson(Map<String, Object?> json) => _$BoxPackageFromJson(json);
}

/// `GET /m/v1/packages` (package-list.schema.json, 1.14).
@freezed
abstract class PackageList with _$PackageList {
  const factory PackageList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool available,
    required bool setUp,
    @Default(<BoxPackage>[]) List<BoxPackage> packages,
    AdminJob? runningJob,
  }) = _PackageList;

  factory PackageList.fromJson(Map<String, Object?> json) => _$PackageListFromJson(json);
}

/// One hit in a nixpkgs package search (package-search-result.schema.json, 1.14).
@freezed
abstract class PackageSearchHit with _$PackageSearchHit {
  const factory PackageSearchHit({
    required String name,
    String? version,
    String? description,
    required bool installed,
  }) = _PackageSearchHit;

  factory PackageSearchHit.fromJson(Map<String, Object?> json) => _$PackageSearchHitFromJson(json);
}

/// `GET /m/v1/packages/search` (package-search-result.schema.json, 1.14).
@freezed
abstract class PackageSearchResult with _$PackageSearchResult {
  const factory PackageSearchResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String query,
    required int total,
    @Default(<PackageSearchHit>[]) List<PackageSearchHit> results,
  }) = _PackageSearchResult;

  factory PackageSearchResult.fromJson(Map<String, Object?> json) => _$PackageSearchResultFromJson(json);
}

/// `POST /m/v1/packages/{name}` (package-action-request.schema.json, 1.14).
@freezed
abstract class PackageActionRequest with _$PackageActionRequest {
  const factory PackageActionRequest({
    @JsonKey(unknownEnumValue: PackageAction.unknown) required PackageAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  }) = _PackageActionRequest;

  factory PackageActionRequest.of(PackageAction action) =>
      PackageActionRequest(action: action, confirm: action.destructive ? true : null);

  factory PackageActionRequest.fromJson(Map<String, Object?> json) => _$PackageActionRequestFromJson(json);
}

/// One addon available on the box (addon-list.schema.json, 1.14).
@freezed
abstract class BoxAddon with _$BoxAddon {
  const factory BoxAddon({
    required String name,
    required String description,
    required bool installed,
    String? version,
    required bool isAgent,
    required bool canRemove,
    required bool canUpdate,
    required bool updateAvailable,
    required bool restartsService,
  }) = _BoxAddon;

  factory BoxAddon.fromJson(Map<String, Object?> json) => _$BoxAddonFromJson(json);
}

/// `GET /m/v1/addons` (addon-list.schema.json, 1.14).
@freezed
abstract class AddonList with _$AddonList {
  const factory AddonList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    @Default(<BoxAddon>[]) List<BoxAddon> addons,
  }) = _AddonList;

  factory AddonList.fromJson(Map<String, Object?> json) => _$AddonListFromJson(json);
}

/// `POST /m/v1/addons/{name}` (addon-action-request.schema.json, 1.14).
@freezed
abstract class AddonActionRequest with _$AddonActionRequest {
  const factory AddonActionRequest({@JsonKey(unknownEnumValue: AddonAction.unknown) required AddonAction action}) =
      _AddonActionRequest;

  factory AddonActionRequest.fromJson(Map<String, Object?> json) => _$AddonActionRequestFromJson(json);
}

/// One local model in the box catalogue (model-list.schema.json, 1.14).
@freezed
abstract class LocalModel with _$LocalModel {
  const factory LocalModel({
    required String id,
    int? sizeBytes,
    int? context,
    int? needMb,
    required bool downloaded,
    required bool loaded,
    required bool isDefault,
  }) = _LocalModel;

  factory LocalModel.fromJson(Map<String, Object?> json) => _$LocalModelFromJson(json);
}

/// `GET /m/v1/models` (model-list.schema.json, 1.14).
@freezed
abstract class ModelList with _$ModelList {
  const factory ModelList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool available,
    String? activeModel,
    String? loadedModel,
    String? device,
    int? gpuFreeMb,
    int? gpuTotalMb,
    String? problem,
    @Default(<LocalModel>[]) List<LocalModel> models,
    AdminJob? runningJob,
  }) = _ModelList;

  factory ModelList.fromJson(Map<String, Object?> json) => _$ModelListFromJson(json);
}

/// `POST /m/v1/models/{id}` (model-action-request.schema.json, 1.14).
@freezed
abstract class ModelActionRequest with _$ModelActionRequest {
  const factory ModelActionRequest({
    @JsonKey(unknownEnumValue: ModelAction.unknown) required ModelAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  }) = _ModelActionRequest;

  factory ModelActionRequest.of(ModelAction action) =>
      ModelActionRequest(action: action, confirm: action.destructive ? true : null);

  factory ModelActionRequest.fromJson(Map<String, Object?> json) => _$ModelActionRequestFromJson(json);
}

/// One Hugging Face repository hit in a local model search (model-search-result.schema.json, 1.14).
@freezed
abstract class ModelSearchHit with _$ModelSearchHit {
  const factory ModelSearchHit({
    required String repo,
    String? ref,
    int? sizeBytes,
    int? needMb,
    bool? fits,
    int? score,
  }) = _ModelSearchHit;

  factory ModelSearchHit.fromJson(Map<String, Object?> json) => _$ModelSearchHitFromJson(json);
}

/// `GET /m/v1/models/search` (model-search-result.schema.json, 1.14).
@freezed
abstract class ModelSearchResult with _$ModelSearchResult {
  const factory ModelSearchResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String query,
    @Default(<ModelSearchHit>[]) List<ModelSearchHit> results,
  }) = _ModelSearchResult;

  factory ModelSearchResult.fromJson(Map<String, Object?> json) => _$ModelSearchResultFromJson(json);
}

/// `POST /m/v1/models/add` (model-add-request.schema.json, 1.14).
@freezed
abstract class ModelAddRequest with _$ModelAddRequest {
  const factory ModelAddRequest({required String ref, @JsonKey(includeIfNull: false) String? name}) = _ModelAddRequest;

  factory ModelAddRequest.fromJson(Map<String, Object?> json) => _$ModelAddRequestFromJson(json);
}

/// `POST /m/v1/models/engine` (model-engine-request.schema.json, 1.14).
@freezed
abstract class ModelEngineRequest with _$ModelEngineRequest {
  const factory ModelEngineRequest({
    @JsonKey(unknownEnumValue: ModelEngineAction.unknown) required ModelEngineAction action,
    @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown) ModelEngineBackend? backend,
    @JsonKey(includeIfNull: false) String? version,
    @JsonKey(includeIfNull: false) bool? confirm,
  }) = _ModelEngineRequest;

  factory ModelEngineRequest.of(ModelEngineAction action, {ModelEngineBackend? backend, String? version}) =>
      ModelEngineRequest(action: action, backend: backend, version: version, confirm: action.destructive ? true : null);

  factory ModelEngineRequest.fromJson(Map<String, Object?> json) => _$ModelEngineRequestFromJson(json);
}
