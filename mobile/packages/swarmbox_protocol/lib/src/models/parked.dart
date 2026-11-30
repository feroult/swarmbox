import 'package:freezed_annotation/freezed_annotation.dart';

import 'agent.dart';
import 'enums.dart';

part 'parked.freezed.dart';
part 'parked.g.dart';

/// A session record with no live tab: an agent the box can wake (parked.schema.json).
@freezed
abstract class Parked with _$Parked {
  const factory Parked({
    required String pinId,
    required String title,
    @JsonKey(unknownEnumValue: AgentKind.unknown) required AgentKind kind,
    required String cwd,
    String? folderId,
    @JsonKey(unknownEnumValue: ResumeMode.unknown) required ResumeMode resume,

    /// Its folder no longer exists.
    required bool missingCwd,
    AgentWorktree? worktree,
  }) = _Parked;

  factory Parked.fromJson(Map<String, Object?> json) => _$ParkedFromJson(json);
}
