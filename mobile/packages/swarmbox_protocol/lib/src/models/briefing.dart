import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

part 'briefing.freezed.dart';
part 'briefing.g.dart';

/// `GET /m/v1/briefing` (1.6): structured N4 micro-briefing prioritizing blocked/pending items, completed work,
/// active work, and merge-ready worktrees (briefing.schema.json).
@freezed
abstract class Briefing with _$Briefing {
  const factory Briefing({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String headline,
    @Default(<BriefingItem>[]) List<BriefingItem> needsYou,
    @Default(<BriefingItem>[]) List<BriefingItem> completed,
    @Default(<BriefingItem>[]) List<BriefingItem> working,
    @Default(<BriefingWorktree>[]) List<BriefingWorktree> worktreesReady,
    @NullableSeqConverter() Seq? sinceSeq,
  }) = _Briefing;

  factory Briefing.fromJson(Map<String, Object?> json) => _$BriefingFromJson(json);
}

/// One entry in `needs_you`, `completed`, or `working` of [Briefing].
@freezed
abstract class BriefingItem with _$BriefingItem {
  const factory BriefingItem({
    @JsonKey(unknownEnumValue: BriefingItemKind.unknown) required BriefingItemKind kind,
    required String id,
    required String title,
    String? detail,
    String? agentId,
    @NullableTimestampConverter() DateTime? at,
  }) = _BriefingItem;

  factory BriefingItem.fromJson(Map<String, Object?> json) => _$BriefingItemFromJson(json);
}

/// One worktree entry in `worktrees_ready` of [Briefing].
@freezed
abstract class BriefingWorktree with _$BriefingWorktree {
  const factory BriefingWorktree({
    required String worktreeId,
    required String folderId,
    required String branch,
    required String base,
    required int ahead,
    required bool canMerge,
    required int conflicts,
  }) = _BriefingWorktree;

  factory BriefingWorktree.fromJson(Map<String, Object?> json) => _$BriefingWorktreeFromJson(json);
}
