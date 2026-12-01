import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'agent.dart';
import 'folder.dart';
import 'parked.dart';
import 'pending.dart';
import 'sysop.dart';
import 'worktree.dart';

part 'snapshot.freezed.dart';
part 'snapshot.g.dart';

/// `GET /m/v1/snapshot`: the whole state at [headSeq] (snapshot.schema.json). Load it on connect and after a reset,
/// then apply the events after [headSeq].
@freezed
abstract class Snapshot with _$Snapshot {
  const factory Snapshot({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String epoch,
    @SeqConverter() required Seq headSeq,
    String? activeAgentId,

    /// In tab order.
    @Default(<Agent>[]) List<Agent> agents,

    /// In the Studio's group order.
    @Default(<Folder>[]) List<Folder> folders,
    @Default(<Worktree>[]) List<Worktree> worktrees,
    @Default(<Parked>[]) List<Parked> parked,

    /// Null when the box has no sysop.
    Sysop? sysop,
    @Default(Pending()) Pending pending,

    /// Highest journal seq acknowledged across devices (1.6); omitted when absent.
    @JsonKey(includeIfNull: false) @NullableSeqConverter() Seq? seenSeq,

    /// Per-tab last seen timestamps across devices (1.6); omitted when absent.
    @JsonKey(includeIfNull: false) @NullableTimestampMapConverter() Map<String, DateTime>? seenAgents,
  }) = _Snapshot;

  factory Snapshot.fromJson(Map<String, Object?> json) => _$SnapshotFromJson(json);
}
