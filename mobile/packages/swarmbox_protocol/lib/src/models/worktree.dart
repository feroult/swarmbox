import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';

part 'worktree.freezed.dart';
part 'worktree.g.dart';

/// A worktree the box made that no tab and no parked session uses: work waiting to be merged (worktree.schema.json).
@freezed
abstract class Worktree with _$Worktree {
  const factory Worktree({
    required String worktreeId,
    required String folderId,
    required String branch,

    /// The branch it merges into.
    required String base,

    /// Its commits not on [base].
    required int ahead,
    required int uncommitted,

    /// A dry-run merge into [base] succeeds.
    required bool canMerge,

    /// Files that would conflict.
    required int conflicts,
    @TimestampConverter() required DateTime createdAt,
  }) = _Worktree;

  factory Worktree.fromJson(Map<String, Object?> json) => _$WorktreeFromJson(json);
}
