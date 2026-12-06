import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

part 'worktree_detail.freezed.dart';
part 'worktree_detail.g.dart';

/// `GET /m/v1/worktrees/{id}` (worktree-detail.schema.json, 1.9): one worktree in full, and its repository's main
/// checkout with the push job, so polling it follows a push.
@freezed
abstract class WorktreeDetail with _$WorktreeDetail {
  const factory WorktreeDetail({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String worktreeId,
    required String folderId,

    /// With the home as `~`.
    required String path,

    /// Null on a detached HEAD.
    String? branch,

    /// The branch it merges into.
    required String base,
    required String head,

    /// Its commits not on [base].
    required int ahead,

    /// Commits of [base] it does not have: what Sync brings.
    required int behind,
    required int uncommitted,
    required bool canMerge,
    @JsonKey(unknownEnumValue: MergeBlock.unknown) MergeBlock? mergeBlock,

    /// Its changes are already in [base].
    required bool landed,
    @Default(<String>[]) List<String> conflictFiles,

    /// Newest first, at most 50.
    @Default(<WorktreeCommit>[]) List<WorktreeCommit> commits,
    required DiffStat diffstat,

    /// At most 100; [diffstat] counts them all.
    @Default(<ChangedFile>[]) List<ChangedFile> files,
    required MainCheckout main,
  }) = _WorktreeDetail;

  factory WorktreeDetail.fromJson(Map<String, Object?> json) => _$WorktreeDetailFromJson(json);
}

/// A commit of a worktree not on its base.
@freezed
abstract class WorktreeCommit with _$WorktreeCommit {
  const factory WorktreeCommit({
    required String sha,
    required String subject,
    required String author,
    @TimestampConverter() required DateTime time,
  }) = _WorktreeCommit;

  factory WorktreeCommit.fromJson(Map<String, Object?> json) => _$WorktreeCommitFromJson(json);
}

/// Changes against the base, all files counted.
@freezed
abstract class DiffStat with _$DiffStat {
  const factory DiffStat({required int files, required int insertions, required int deletions}) = _DiffStat;

  factory DiffStat.fromJson(Map<String, Object?> json) => _$DiffStatFromJson(json);
}

/// A file changed against the base.
@freezed
abstract class ChangedFile with _$ChangedFile {
  const factory ChangedFile({
    /// Relative to the worktree's root.
    required String path,
    @JsonKey(unknownEnumValue: FileChange.unknown) required FileChange status,
    required int added,
    required int deleted,
  }) = _ChangedFile;

  factory ChangedFile.fromJson(Map<String, Object?> json) => _$ChangedFileFromJson(json);
}

/// The repository's main checkout: what Merge writes into and Push sends.
@freezed
abstract class MainCheckout with _$MainCheckout {
  const factory MainCheckout({
    String? branch,
    required int uncommitted,
    String? upstream,

    /// Commits not on the upstream: what Push sends.
    required int ahead,
    required int behind,

    /// The last push while it is worth showing.
    PushJob? push,
  }) = _MainCheckout;

  factory MainCheckout.fromJson(Map<String, Object?> json) => _$MainCheckoutFromJson(json);
}

/// A push of a repository (push-job.schema.json `job`, 1.9): it changes as it runs and ends pushed or push_failed.
@freezed
abstract class PushJob with _$PushJob {
  const factory PushJob({
    required String jobId,
    @JsonKey(unknownEnumValue: PushState.unknown) required PushState state,
    @JsonKey(unknownEnumValue: PushPhase.unknown) required PushPhase phase,
    String? hook,
    required String branch,
    String? upstream,
    @TimestampConverter() required DateTime startedAt,
    @NullableTimestampConverter() DateTime? finishedAt,

    /// By the box's clock.
    required int elapsedMs,

    /// The output's last 4096 characters.
    required String output,
    String? error,

    /// Commits sent, once pushed.
    int? commits,
  }) = _PushJob;

  factory PushJob.fromJson(Map<String, Object?> json) => _$PushJobFromJson(json);
}

/// `POST /m/v1/worktrees/{id}/push`'s answer (1.9): the push started.
@freezed
abstract class PushStarted with _$PushStarted {
  const factory PushStarted({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required PushJob job,
  }) = _PushStarted;

  factory PushStarted.fromJson(Map<String, Object?> json) => _$PushStartedFromJson(json);
}

/// `GET /m/v1/worktrees/{id}/diff?file=` (diff.schema.json, 1.9): the unified diff against the base, at most 256 KiB.
@freezed
abstract class WorktreeDiff with _$WorktreeDiff {
  const factory WorktreeDiff({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String worktreeId,
    required String base,
    String? branch,

    /// The one file asked for.
    String? file,
    required String text,
    required bool truncated,
  }) = _WorktreeDiff;

  factory WorktreeDiff.fromJson(Map<String, Object?> json) => _$WorktreeDiffFromJson(json);
}

/// `POST /m/v1/worktrees/{id}/sync` (1.9): merge the base in, or rebase onto it.
@freezed
abstract class SyncWorktreeRequest with _$SyncWorktreeRequest {
  const factory SyncWorktreeRequest({@JsonKey(includeIfNull: false) bool? rebase}) = _SyncWorktreeRequest;

  factory SyncWorktreeRequest.fromJson(Map<String, Object?> json) => _$SyncWorktreeRequestFromJson(json);
}

/// `POST /m/v1/worktrees/{id}/sync`'s answer (1.9): synced, or a conflict the box aborted.
@freezed
abstract class SyncWorktreeResult with _$SyncWorktreeResult {
  const factory SyncWorktreeResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required bool synced,
    required bool conflict,
    @JsonKey(unknownEnumValue: SyncMode.unknown) required SyncMode mode,
    @Default(<String>[]) List<String> files,
    required int ahead,
    required int behind,
    String? message,
  }) = _SyncWorktreeResult;

  factory SyncWorktreeResult.fromJson(Map<String, Object?> json) => _$SyncWorktreeResultFromJson(json);
}

/// `POST /m/v1/worktrees/{id}/remove` (1.9): [confirm] is always true; [force] loses uncommitted and unmerged work.
@freezed
abstract class RemoveWorktreeRequest with _$RemoveWorktreeRequest {
  const factory RemoveWorktreeRequest({@Default(true) bool confirm, @JsonKey(includeIfNull: false) bool? force}) =
      _RemoveWorktreeRequest;

  factory RemoveWorktreeRequest.fromJson(Map<String, Object?> json) => _$RemoveWorktreeRequestFromJson(json);
}
