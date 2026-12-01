import 'package:freezed_annotation/freezed_annotation.dart';

import '../models/enums.dart';
import '../wire/converters.dart';
import '../wire/seq.dart';

part 'frame.freezed.dart';
part 'frame.g.dart';

/// A control frame of `WS /m/v1/events/ws`: not journalled, no seq (frame.schema.json). A frame type this app does
/// not know reads as [UnknownFrame] and is ignored.
@Freezed(unionKey: 'type', fallbackUnion: 'unknown')
sealed class ControlFrame with _$ControlFrame {
  /// The box's first frame.
  @FreezedUnionValue('hello')
  const factory ControlFrame.hello({
    @SeqConverter() required Seq headSeq,
    required String epoch,
    @TimestampConverter() required DateTime serverTime,
    required int heartbeatS,
  }) = HelloFrame;

  /// Load the snapshot, then resume from its head_seq.
  @FreezedUnionValue('reset')
  const factory ControlFrame.reset({@JsonKey(unknownEnumValue: ResetReason.unknown) required ResetReason reason}) =
      ResetFrame;

  @FreezedUnionValue('ping')
  const factory ControlFrame.ping() = PingFrame;

  @FreezedUnionValue('pong')
  const factory ControlFrame.pong() = PongFrame;

  /// The app tells the box whether it is looking.
  @FreezedUnionValue('presence')
  const factory ControlFrame.presence({
    @JsonKey(unknownEnumValue: PresenceState.unknown) required PresenceState state,
    @JsonKey(includeIfNull: false) String? agentId,
  }) = PresenceFrame;

  /// The app tells the box what it has seen.
  @FreezedUnionValue('ack')
  const factory ControlFrame.ack({@SeqConverter() required Seq seq}) = AckFrame;

  /// Cross-device read state synced from Web Studio or another device (1.6).
  @FreezedUnionValue('read.synced')
  const factory ControlFrame.readSynced({
    @NullableSeqConverter() Seq? seenSeq,
    @TimestampMapConverter() @Default(<String, DateTime>{}) Map<String, DateTime> seenAgents,
  }) = ReadSyncedFrame;

  /// Live agent activity pulse, never journalled (1.6).
  @FreezedUnionValue('agent.pulse')
  const factory ControlFrame.agentPulse({
    required String agentId,
    @JsonKey(unknownEnumValue: PulseKind.unknown) required PulseKind kind,
    required String label,
    @JsonKey(includeIfNull: false) int? progress,
  }) = AgentPulseFrame;

  const factory ControlFrame.unknown() = UnknownFrame;

  factory ControlFrame.fromJson(Map<String, Object?> json) => _$ControlFrameFromJson(json);

  /// Whether a message of the events socket is a control frame rather than an event: every event carries its
  /// envelope's version `v` (event.schema.json), no frame does (frame.schema.json).
  static bool isFrame(Map<String, Object?> json) => !json.containsKey('v');
}
