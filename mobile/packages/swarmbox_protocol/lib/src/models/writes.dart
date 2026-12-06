import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'commands.dart';
import 'enums.dart';
import 'previews.dart';

part 'writes.freezed.dart';
part 'writes.g.dart';

/// `POST /m/v1/previews/{port}/share`'s answer (preview-share-result.schema.json, 1.10): the port is shared.
@freezed
abstract class PreviewShareResult with _$PreviewShareResult {
  const factory PreviewShareResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required int port,
    String? name,
    required PreviewUrls urls,
  }) = _PreviewShareResult;

  factory PreviewShareResult.fromJson(Map<String, Object?> json) => _$PreviewShareResultFromJson(json);
}

/// `DELETE /m/v1/previews/{port}` (1.10): [confirm] true when the port still answers; absent for a down one.
@freezed
abstract class RemovePreviewRequest with _$RemovePreviewRequest {
  const factory RemovePreviewRequest({@JsonKey(includeIfNull: false) bool? confirm}) = _RemovePreviewRequest;

  factory RemovePreviewRequest.fromJson(Map<String, Object?> json) => _$RemovePreviewRequestFromJson(json);
}

/// `DELETE /m/v1/previews/{port}` and `POST /m/v1/previews/prune`'s answer (1.10): the ports no longer shared.
@freezed
abstract class PreviewRemoveResult with _$PreviewRemoveResult {
  const factory PreviewRemoveResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    @Default(<int>[]) List<int> removed,
  }) = _PreviewRemoveResult;

  factory PreviewRemoveResult.fromJson(Map<String, Object?> json) => _$PreviewRemoveResultFromJson(json);
}

/// `PATCH /m/v1/parked/{pin_id}` (1.10): a parked session's new title.
@freezed
abstract class RenameParkedRequest with _$RenameParkedRequest {
  const factory RenameParkedRequest({required String title}) = _RenameParkedRequest;

  factory RenameParkedRequest.fromJson(Map<String, Object?> json) => _$RenameParkedRequestFromJson(json);
}

/// `DELETE /m/v1/parked/{pin_id}` (1.10): [confirm] is always true.
@freezed
abstract class ForgetParkedRequest with _$ForgetParkedRequest {
  const factory ForgetParkedRequest({@Default(true) bool confirm}) = _ForgetParkedRequest;

  factory ForgetParkedRequest.fromJson(Map<String, Object?> json) => _$ForgetParkedRequestFromJson(json);
}

/// `POST /m/v1/worktrees/{id}/commit` (1.10): the worktree's agent commits; [thenMerge] queues a merge after it.
@freezed
abstract class CommitWorktreeRequest with _$CommitWorktreeRequest {
  const factory CommitWorktreeRequest({@JsonKey(includeIfNull: false) MergeWorktreeRequest? thenMerge}) =
      _CommitWorktreeRequest;

  factory CommitWorktreeRequest.fromJson(Map<String, Object?> json) => _$CommitWorktreeRequestFromJson(json);
}

/// The answer of commit, resolve and cancelling a queued merge (worktree-agent-result.schema.json, 1.10): the agent
/// the box typed into, and whether a merge now waits for its commit.
@freezed
abstract class WorktreeAgentResult with _$WorktreeAgentResult {
  const factory WorktreeAgentResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    String? agentId,
    required bool queued,
    String? goalId,
  }) = _WorktreeAgentResult;

  factory WorktreeAgentResult.fromJson(Map<String, Object?> json) => _$WorktreeAgentResultFromJson(json);
}

/// `POST /m/v1/repos/{repo}/main` (1.10): an action on the main checkout; `undo_merge` carries [confirm].
@freezed
abstract class RepoMainRequest with _$RepoMainRequest {
  const factory RepoMainRequest({
    @JsonKey(unknownEnumValue: RepoMainAction.unknown) required RepoMainAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  }) = _RepoMainRequest;

  /// The request for [action], confirmed when it is destructive.
  factory RepoMainRequest.of(RepoMainAction action) =>
      RepoMainRequest(action: action, confirm: action.destructive ? true : null);

  factory RepoMainRequest.fromJson(Map<String, Object?> json) => _$RepoMainRequestFromJson(json);
}

/// `POST /m/v1/repos/{repo}/merge-all` (1.10): [confirm] is always true; [squash] and [clean] are each merge's.
@freezed
abstract class MergeAllRequest with _$MergeAllRequest {
  const factory MergeAllRequest({
    @Default(true) bool confirm,
    @JsonKey(includeIfNull: false) bool? squash,
    @JsonKey(includeIfNull: false) bool? clean,
  }) = _MergeAllRequest;

  factory MergeAllRequest.fromJson(Map<String, Object?> json) => _$MergeAllRequestFromJson(json);
}

/// `POST /m/v1/repos/{repo}/merge-all`'s answer (merge-all-result.schema.json, 1.10): each worktree merged, queued
/// after its agent's commit, or refused with its reason, in the order the box went.
@freezed
abstract class MergeAllResult with _$MergeAllResult {
  const factory MergeAllResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    @Default(<MergeAllEntry>[]) List<MergeAllEntry> merged,
    @Default(<MergeAllEntry>[]) List<MergeAllEntry> queued,
    @Default(<MergeAllEntry>[]) List<MergeAllEntry> refused,
  }) = _MergeAllResult;

  factory MergeAllResult.fromJson(Map<String, Object?> json) => _$MergeAllResultFromJson(json);
}

/// One worktree in a [MergeAllResult].
@freezed
abstract class MergeAllEntry with _$MergeAllEntry {
  const factory MergeAllEntry({
    required String worktreeId,
    required String branch,

    /// Null when merged.
    @JsonKey(unknownEnumValue: MergeAllReason.unknown) MergeAllReason? reason,

    /// The box's words, when it has more to say.
    String? message,
  }) = _MergeAllEntry;

  factory MergeAllEntry.fromJson(Map<String, Object?> json) => _$MergeAllEntryFromJson(json);
}
