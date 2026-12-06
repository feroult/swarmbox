import 'package:freezed_annotation/freezed_annotation.dart';

part 'terminal_frame.freezed.dart';
part 'terminal_frame.g.dart';

/// A text frame of `WS /m/v1/agents/{id}/terminal/ws` (1.13, terminal-frame.schema.json); the binary frames are the
/// terminal's output. A frame type this app does not know reads as [UnknownTerminalFrame] and is ignored.
@Freezed(unionKey: 'type', fallbackUnion: 'unknown')
sealed class TerminalFrame with _$TerminalFrame {
  /// The box's first frame.
  @FreezedUnionValue('hello')
  const factory TerminalFrame.hello({required String agentId, required int heartbeatS}) = TerminalHelloFrame;

  /// A fresh terminal of this size: the bytes that follow repaint its history and screen, then go on live.
  @FreezedUnionValue('replay')
  const factory TerminalFrame.replay({
    required int cols,
    required int rows,
    @JsonKey(includeIfNull: false) bool? altScreen,
  }) = TerminalReplayFrame;

  /// The PTY took another size: what follows is laid out for it.
  @FreezedUnionValue('size')
  const factory TerminalFrame.size({required int cols, required int rows}) = TerminalSizeFrame;

  @FreezedUnionValue('ping')
  const factory TerminalFrame.ping() = TerminalPingFrame;

  @FreezedUnionValue('pong')
  const factory TerminalFrame.pong() = TerminalPongFrame;

  const factory TerminalFrame.unknown() = UnknownTerminalFrame;

  factory TerminalFrame.fromJson(Map<String, Object?> json) => _$TerminalFrameFromJson(json);
}
