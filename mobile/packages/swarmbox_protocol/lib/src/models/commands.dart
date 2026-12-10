import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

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
/// 1.14 (capability `uploads`) adds optional [attachments] (box paths from `POST /uploads`) for `run` mode.
@freezed
abstract class SendRequest with _$SendRequest {
  const factory SendRequest({
    required String mode,
    required String text,
    @JsonKey(includeIfNull: false) List<String>? attachments,
  }) = _SendRequest;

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

/// `POST /m/v1/agents` (1.7; agent-create-request.schema.json): opens a tab: a shell or an agent. Optional fields are
/// omitted when absent. [newFolder] (1.18, capability `agents.new_folder`): [cwd] does not exist yet, the box makes it
/// first; it needs [cwd] and refuses [worktreeChoice].
@freezed
abstract class CreateAgentRequest with _$CreateAgentRequest {
  @Assert('newFolder == null || (cwd != null && worktreeChoice == null)', 'a new folder needs cwd and no worktree')
  const factory CreateAgentRequest({
    required String kind,
    @JsonKey(includeIfNull: false) String? cwd,
    @JsonKey(includeIfNull: false) String? title,
    @JsonKey(includeIfNull: false) String? worktreeChoice,
    @JsonKey(includeIfNull: false) String? resume,
    @JsonKey(includeIfNull: false) NewFolderRequest? newFolder,
  }) = _CreateAgentRequest;

  factory CreateAgentRequest.fromJson(Map<String, Object?> json) => _$CreateAgentRequestFromJson(json);
}

/// `new_folder` of `POST /m/v1/agents` (1.18): make the folder, and run `git init` in it when [gitInit].
@freezed
abstract class NewFolderRequest with _$NewFolderRequest {
  const factory NewFolderRequest({required bool gitInit}) = _NewFolderRequest;

  factory NewFolderRequest.fromJson(Map<String, Object?> json) => _$NewFolderRequestFromJson(json);
}

/// `POST /m/v1/agents`'s answer (1.7): the tab opened.
@freezed
abstract class CreateAgentResult with _$CreateAgentResult {
  const factory CreateAgentResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required String agentId,
    String? goalId,
  }) = _CreateAgentResult;

  factory CreateAgentResult.fromJson(Map<String, Object?> json) => _$CreateAgentResultFromJson(json);
}

/// `POST /m/v1/agents/{id}/close` (1.7; agent-close-request.schema.json): [dropPin] forgets the session record,
/// [park] (1.10, capability `agents.park`) keeps it as a parked session; never both.
@freezed
abstract class CloseAgentRequest with _$CloseAgentRequest {
  @Assert('dropPin == null || park == null', 'park and drop_pin say opposite things')
  const factory CloseAgentRequest({
    @JsonKey(includeIfNull: false) bool? dropPin,
    @JsonKey(includeIfNull: false) bool? park,
  }) = _CloseAgentRequest;

  factory CloseAgentRequest.fromJson(Map<String, Object?> json) => _$CloseAgentRequestFromJson(json);
}

/// `POST /m/v1/agents/{id}/rename` (1.7).
@freezed
abstract class RenameAgentRequest with _$RenameAgentRequest {
  const factory RenameAgentRequest({required String title}) = _RenameAgentRequest;

  factory RenameAgentRequest.fromJson(Map<String, Object?> json) => _$RenameAgentRequestFromJson(json);
}

/// `POST /m/v1/agents/{id}/dialog/{option_id}` (1.7): the dialog answered is the one named, or the box refuses
/// (`dialog_expired`).
@freezed
abstract class RespondDialogRequest with _$RespondDialogRequest {
  const factory RespondDialogRequest({required String dialogId}) = _RespondDialogRequest;

  factory RespondDialogRequest.fromJson(Map<String, Object?> json) => _$RespondDialogRequestFromJson(json);
}

/// `POST /m/v1/parked/{pin_id}/wake` (1.7).
@freezed
abstract class WakeParkedRequest with _$WakeParkedRequest {
  const factory WakeParkedRequest({@JsonKey(includeIfNull: false) String? worktreeChoice}) = _WakeParkedRequest;

  factory WakeParkedRequest.fromJson(Map<String, Object?> json) => _$WakeParkedRequestFromJson(json);
}

/// `POST /m/v1/parked/{pin_id}/wake`'s answer (1.7).
@freezed
abstract class WakeParkedResult with _$WakeParkedResult {
  const factory WakeParkedResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required String agentId,
    required bool alreadyLive,
    String? goalId,
  }) = _WakeParkedResult;

  factory WakeParkedResult.fromJson(Map<String, Object?> json) => _$WakeParkedResultFromJson(json);
}

/// `POST /m/v1/worktrees/{id}/merge` (1.7).
@freezed
abstract class MergeWorktreeRequest with _$MergeWorktreeRequest {
  const factory MergeWorktreeRequest({
    @JsonKey(includeIfNull: false) bool? squash,
    @JsonKey(includeIfNull: false) bool? clean,
  }) = _MergeWorktreeRequest;

  factory MergeWorktreeRequest.fromJson(Map<String, Object?> json) => _$MergeWorktreeRequestFromJson(json);
}

/// `POST /m/v1/worktrees/{id}/merge`'s answer (1.7): merged, or a conflict (the repository stays clean) for the
/// person to hand to the sysop.
@freezed
abstract class MergeWorktreeResult with _$MergeWorktreeResult {
  const factory MergeWorktreeResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required bool merged,
    required bool conflict,
    @Default(<String>[]) List<String> files,
    String? message,
  }) = _MergeWorktreeResult;

  factory MergeWorktreeResult.fromJson(Map<String, Object?> json) => _$MergeWorktreeResultFromJson(json);
}

/// `PATCH /m/v1/sysop/config` (1.7 `autonomy`; 1.14 adds brain, model, countdown, autoname, autocontext, summaries).
/// Every field is optional, at least one must be sent.
@freezed
abstract class UpdateSysopConfigRequest with _$UpdateSysopConfigRequest {
  const factory UpdateSysopConfigRequest({
    @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown) Autonomy? autonomy,
    @JsonKey(includeIfNull: false) String? brain,
    @JsonKey(includeIfNull: false) String? model,
    @JsonKey(includeIfNull: false) int? countdown,
    @JsonKey(includeIfNull: false) bool? autoname,
    @JsonKey(includeIfNull: false) bool? autocontext,
    @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
  }) = _UpdateSysopConfigRequest;

  factory UpdateSysopConfigRequest.fromJson(Map<String, Object?> json) => _$UpdateSysopConfigRequestFromJson(json);
}

/// What the box did with a recording's words in preview (1.7).
enum VoiceTranscribeState {
  transcribed,
  @JsonValue('nothing_heard')
  nothingHeard,
  unknown,
}

/// `POST /m/v1/voice/transcribe`'s answer (1.7): the words and how sure the box is, no goal made.
@freezed
abstract class VoiceTranscriptResult with _$VoiceTranscriptResult {
  const factory VoiceTranscriptResult({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required bool ok,
    required String text,
    required double confidence,
    @Default(false) bool riskyHint,
    @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown)
    @Default(VoiceTranscribeState.transcribed)
    VoiceTranscribeState state,
    String? message,
  }) = _VoiceTranscriptResult;

  factory VoiceTranscriptResult.fromJson(Map<String, Object?> json) => _$VoiceTranscriptResultFromJson(json);
}
