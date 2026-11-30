import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';
import 'goal.dart';

part 'sysop.freezed.dart';
part 'sysop.g.dart';

/// The sysop as the app sees it (sysop.schema.json).
@freezed
abstract class Sysop with _$Sysop {
  const factory Sysop({
    /// Its process is running.
    required bool up,
    @JsonKey(unknownEnumValue: BusState.unknown) required BusState bus,
    @JsonKey(unknownEnumValue: SysopState.unknown) required SysopState state,

    /// One line of what it is doing.
    required String sentence,
    @JsonKey(unknownEnumValue: Autonomy.unknown) required Autonomy autonomy,
    required int queueLen,

    /// The last goals, oldest first (at most 15).
    @Default(<Goal>[]) List<Goal> goals,
  }) = _Sysop;

  factory Sysop.fromJson(Map<String, Object?> json) => _$SysopFromJson(json);
}
