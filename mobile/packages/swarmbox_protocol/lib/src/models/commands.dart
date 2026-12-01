import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';

part 'commands.freezed.dart';
part 'commands.g.dart';

/// `GET /m/v1/agents/{id}/screen`: the tab's redacted screen, for the Lens (1.3).
@freezed
abstract class AgentScreen with _$AgentScreen {
  const factory AgentScreen({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String agentId,
    @Default(<String>[]) List<String> lines,
    required String sig,
    required bool altScreen,

    /// The lines' colours (1.5), one list of runs per line, when the box has them; null: plain text with marks.
    @JsonKey(includeIfNull: false) List<List<ScreenRun>>? styles,
  }) = _AgentScreen;

  factory AgentScreen.fromJson(Map<String, Object?> json) => _$AgentScreenFromJson(json);
}

/// Characters of a screen's line with one style (1.5): from [at], [len] of them (code points). A colour is a palette
/// index (an `int`, 0 to 255) or `#rrggbb` (a `String`); the flags are true or absent.
@freezed
abstract class ScreenRun with _$ScreenRun {
  const factory ScreenRun({
    required int at,
    required int len,
    @JsonKey(includeIfNull: false) Object? fg,
    @JsonKey(includeIfNull: false) Object? bg,
    @JsonKey(includeIfNull: false) bool? bold,
    @JsonKey(includeIfNull: false) bool? dim,
    @JsonKey(includeIfNull: false) bool? italic,
    @JsonKey(includeIfNull: false) bool? underline,
    @JsonKey(includeIfNull: false) bool? inverse,
  }) = _ScreenRun;

  factory ScreenRun.fromJson(Map<String, Object?> json) => _$ScreenRunFromJson(json);
}

/// `POST /m/v1/sysop/goals`: a goal in words; [agentHint] is the pointed agent (1.3).
@freezed
abstract class GoalRequest with _$GoalRequest {
  const factory GoalRequest({
    required String text,
    required String? agentHint,
    @JsonKey(includeIfNull: false) String? clientId,
  }) = _GoalRequest;

  factory GoalRequest.fromJson(Map<String, Object?> json) => _$GoalRequestFromJson(json);
}

/// `POST /m/v1/approvals/{id}`: `allow` or `cancel` (1.3).
@freezed
abstract class DecisionRequest with _$DecisionRequest {
  const factory DecisionRequest({required String decision}) = _DecisionRequest;

  factory DecisionRequest.fromJson(Map<String, Object?> json) => _$DecisionRequestFromJson(json);
}

/// `POST /m/v1/questions/{id}`: the answer, in words or an option's text (1.3).
@freezed
abstract class AnswerRequest with _$AnswerRequest {
  const factory AnswerRequest({required String answer}) = _AnswerRequest;

  factory AnswerRequest.fromJson(Map<String, Object?> json) => _$AnswerRequestFromJson(json);
}

/// `POST /m/v1/agents/{id}/send`: `run` a line, or `input` keys (`{Enter}`, `{Esc}`) to answer the agent's dialog (1.3).
@freezed
abstract class SendRequest with _$SendRequest {
  const factory SendRequest({required String mode, required String text}) = _SendRequest;

  factory SendRequest.fromJson(Map<String, Object?> json) => _$SendRequestFromJson(json);
}

/// `PUT /m/v1/agents/{id}/size`: the tab's PTY at the app's full-screen terminal, the app its active device (1.4).
@freezed
abstract class SizeRequest with _$SizeRequest {
  const factory SizeRequest({required int cols, required int rows}) = _SizeRequest;

  factory SizeRequest.fromJson(Map<String, Object?> json) => _$SizeRequestFromJson(json);
}

/// A command the box took; what follows comes through the journal (1.3).
@freezed
abstract class CommandAck with _$CommandAck {
  const factory CommandAck({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    String? goalId,
  }) = _CommandAck;

  factory CommandAck.fromJson(Map<String, Object?> json) => _$CommandAckFromJson(json);
}

/// What the box did with a recording's words (1.3).
enum VoiceState {
  sent,
  @JsonValue('nothing_heard')
  nothingHeard,
  @JsonValue('no_listener')
  noListener,
  busy,
  @JsonValue('bus_down')
  busDown,
  unknown,
}

/// `POST /m/v1/voice/audio`'s answer (1.3).
@freezed
abstract class VoiceResult with _$VoiceResult {
  const factory VoiceResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    @JsonKey(unknownEnumValue: VoiceState.unknown) required VoiceState state,
    String? message,
  }) = _VoiceResult;

  factory VoiceResult.fromJson(Map<String, Object?> json) => _$VoiceResultFromJson(json);
}
