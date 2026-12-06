import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

part 'box_settings.freezed.dart';
part 'box_settings.g.dart';

/// `GET /m/v1/box/settings`, and `PATCH`'s answer (box-settings.schema.json, 1.12): the box's settings that matter on
/// a phone, and read-only facts about it.
@freezed
abstract class BoxSettings with _$BoxSettings {
  const factory BoxSettings({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,

    /// The language the box writes to agents in; `auto` is the interface's.
    @JsonKey(unknownEnumValue: UiLanguage.unknown) required UiLanguage agentLanguage,

    /// The Studio's words; `auto` lets each device show its own.
    @JsonKey(unknownEnumValue: UiLanguage.unknown) required UiLanguage uiLanguage,

    /// The agent a new session starts with; null when none is installed.
    required String? defaultAgent,

    /// The installed agents, the choices of [defaultAgent], the default first.
    @Default(<BoxAgent>[]) List<BoxAgent> agents,
    @JsonKey(unknownEnumValue: WorktreeMode.unknown) required WorktreeMode worktreeMode,
    required BoxFacts facts,
  }) = _BoxSettings;

  factory BoxSettings.fromJson(Map<String, Object?> json) => _$BoxSettingsFromJson(json);
}

/// An agent installed in the box: its id and what the Studio calls it.
@freezed
abstract class BoxAgent with _$BoxAgent {
  const factory BoxAgent({required String id, required String name}) = _BoxAgent;

  factory BoxAgent.fromJson(Map<String, Object?> json) => _$BoxAgentFromJson(json);
}

/// Read-only facts about the box, each null when it cannot tell.
@freezed
abstract class BoxFacts with _$BoxFacts {
  const factory BoxFacts({
    required String version,
    required String? commit,
    required String? image,
    required String? voiceModel,
    required int? packages,
    required int? localModels,
    required int? addons,
  }) = _BoxFacts;

  factory BoxFacts.fromJson(Map<String, Object?> json) => _$BoxFactsFromJson(json);
}

/// `PATCH /m/v1/box/settings` (box-settings-request.schema.json, 1.12): what changes; what is null stays.
@freezed
abstract class UpdateBoxSettingsRequest with _$UpdateBoxSettingsRequest {
  const factory UpdateBoxSettingsRequest({
    @JsonKey(includeIfNull: false) UiLanguage? agentLanguage,
    @JsonKey(includeIfNull: false) UiLanguage? uiLanguage,
    @JsonKey(includeIfNull: false) String? defaultAgent,
    @JsonKey(includeIfNull: false) WorktreeMode? worktreeMode,
  }) = _UpdateBoxSettingsRequest;

  factory UpdateBoxSettingsRequest.fromJson(Map<String, Object?> json) => _$UpdateBoxSettingsRequestFromJson(json);
}
