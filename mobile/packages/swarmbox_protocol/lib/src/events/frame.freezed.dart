// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'frame.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;
ControlFrame _$ControlFrameFromJson(Map<String, dynamic> json) {
  switch (json['type']) {
    case 'hello':
      return HelloFrame.fromJson(json);
    case 'reset':
      return ResetFrame.fromJson(json);
    case 'ping':
      return PingFrame.fromJson(json);
    case 'pong':
      return PongFrame.fromJson(json);
    case 'presence':
      return PresenceFrame.fromJson(json);
    case 'ack':
      return AckFrame.fromJson(json);
    case 'read.synced':
      return ReadSyncedFrame.fromJson(json);
    case 'agent.pulse':
      return AgentPulseFrame.fromJson(json);

    default:
      return UnknownFrame.fromJson(json);
  }
}

/// @nodoc
mixin _$ControlFrame {
  /// Serializes this ControlFrame to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is ControlFrame);
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'ControlFrame()';
  }
}

/// @nodoc
class $ControlFrameCopyWith<$Res> {
  $ControlFrameCopyWith(ControlFrame _, $Res Function(ControlFrame) __);
}

/// Adds pattern-matching-related methods to [ControlFrame].
extension ControlFramePatterns on ControlFrame {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>({
    TResult Function(HelloFrame value)? hello,
    TResult Function(ResetFrame value)? reset,
    TResult Function(PingFrame value)? ping,
    TResult Function(PongFrame value)? pong,
    TResult Function(PresenceFrame value)? presence,
    TResult Function(AckFrame value)? ack,
    TResult Function(ReadSyncedFrame value)? readSynced,
    TResult Function(AgentPulseFrame value)? agentPulse,
    TResult Function(UnknownFrame value)? unknown,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case HelloFrame() when hello != null:
        return hello(_that);
      case ResetFrame() when reset != null:
        return reset(_that);
      case PingFrame() when ping != null:
        return ping(_that);
      case PongFrame() when pong != null:
        return pong(_that);
      case PresenceFrame() when presence != null:
        return presence(_that);
      case AckFrame() when ack != null:
        return ack(_that);
      case ReadSyncedFrame() when readSynced != null:
        return readSynced(_that);
      case AgentPulseFrame() when agentPulse != null:
        return agentPulse(_that);
      case UnknownFrame() when unknown != null:
        return unknown(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(HelloFrame value) hello,
    required TResult Function(ResetFrame value) reset,
    required TResult Function(PingFrame value) ping,
    required TResult Function(PongFrame value) pong,
    required TResult Function(PresenceFrame value) presence,
    required TResult Function(AckFrame value) ack,
    required TResult Function(ReadSyncedFrame value) readSynced,
    required TResult Function(AgentPulseFrame value) agentPulse,
    required TResult Function(UnknownFrame value) unknown,
  }) {
    final _that = this;
    switch (_that) {
      case HelloFrame():
        return hello(_that);
      case ResetFrame():
        return reset(_that);
      case PingFrame():
        return ping(_that);
      case PongFrame():
        return pong(_that);
      case PresenceFrame():
        return presence(_that);
      case AckFrame():
        return ack(_that);
      case ReadSyncedFrame():
        return readSynced(_that);
      case AgentPulseFrame():
        return agentPulse(_that);
      case UnknownFrame():
        return unknown(_that);
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(HelloFrame value)? hello,
    TResult? Function(ResetFrame value)? reset,
    TResult? Function(PingFrame value)? ping,
    TResult? Function(PongFrame value)? pong,
    TResult? Function(PresenceFrame value)? presence,
    TResult? Function(AckFrame value)? ack,
    TResult? Function(ReadSyncedFrame value)? readSynced,
    TResult? Function(AgentPulseFrame value)? agentPulse,
    TResult? Function(UnknownFrame value)? unknown,
  }) {
    final _that = this;
    switch (_that) {
      case HelloFrame() when hello != null:
        return hello(_that);
      case ResetFrame() when reset != null:
        return reset(_that);
      case PingFrame() when ping != null:
        return ping(_that);
      case PongFrame() when pong != null:
        return pong(_that);
      case PresenceFrame() when presence != null:
        return presence(_that);
      case AckFrame() when ack != null:
        return ack(_that);
      case ReadSyncedFrame() when readSynced != null:
        return readSynced(_that);
      case AgentPulseFrame() when agentPulse != null:
        return agentPulse(_that);
      case UnknownFrame() when unknown != null:
        return unknown(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>({
    TResult Function(
      @SeqConverter() Seq headSeq,
      String epoch,
      @TimestampConverter() DateTime serverTime,
      int heartbeatS,
    )?
    hello,
    TResult Function(@JsonKey(unknownEnumValue: ResetReason.unknown) ResetReason reason)? reset,
    TResult Function()? ping,
    TResult Function()? pong,
    TResult Function(
      @JsonKey(unknownEnumValue: PresenceState.unknown) PresenceState state,
      @JsonKey(includeIfNull: false) String? agentId,
    )?
    presence,
    TResult Function(@SeqConverter() Seq seq)? ack,
    TResult Function(@NullableSeqConverter() Seq? seenSeq, @TimestampMapConverter() Map<String, DateTime> seenAgents)?
    readSynced,
    TResult Function(
      String agentId,
      @JsonKey(unknownEnumValue: PulseKind.unknown) PulseKind kind,
      String label,
      @JsonKey(includeIfNull: false) int? progress,
    )?
    agentPulse,
    TResult Function()? unknown,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case HelloFrame() when hello != null:
        return hello(_that.headSeq, _that.epoch, _that.serverTime, _that.heartbeatS);
      case ResetFrame() when reset != null:
        return reset(_that.reason);
      case PingFrame() when ping != null:
        return ping();
      case PongFrame() when pong != null:
        return pong();
      case PresenceFrame() when presence != null:
        return presence(_that.state, _that.agentId);
      case AckFrame() when ack != null:
        return ack(_that.seq);
      case ReadSyncedFrame() when readSynced != null:
        return readSynced(_that.seenSeq, _that.seenAgents);
      case AgentPulseFrame() when agentPulse != null:
        return agentPulse(_that.agentId, _that.kind, _that.label, _that.progress);
      case UnknownFrame() when unknown != null:
        return unknown();
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>({
    required TResult Function(
      @SeqConverter() Seq headSeq,
      String epoch,
      @TimestampConverter() DateTime serverTime,
      int heartbeatS,
    )
    hello,
    required TResult Function(@JsonKey(unknownEnumValue: ResetReason.unknown) ResetReason reason) reset,
    required TResult Function() ping,
    required TResult Function() pong,
    required TResult Function(
      @JsonKey(unknownEnumValue: PresenceState.unknown) PresenceState state,
      @JsonKey(includeIfNull: false) String? agentId,
    )
    presence,
    required TResult Function(@SeqConverter() Seq seq) ack,
    required TResult Function(
      @NullableSeqConverter() Seq? seenSeq,
      @TimestampMapConverter() Map<String, DateTime> seenAgents,
    )
    readSynced,
    required TResult Function(
      String agentId,
      @JsonKey(unknownEnumValue: PulseKind.unknown) PulseKind kind,
      String label,
      @JsonKey(includeIfNull: false) int? progress,
    )
    agentPulse,
    required TResult Function() unknown,
  }) {
    final _that = this;
    switch (_that) {
      case HelloFrame():
        return hello(_that.headSeq, _that.epoch, _that.serverTime, _that.heartbeatS);
      case ResetFrame():
        return reset(_that.reason);
      case PingFrame():
        return ping();
      case PongFrame():
        return pong();
      case PresenceFrame():
        return presence(_that.state, _that.agentId);
      case AckFrame():
        return ack(_that.seq);
      case ReadSyncedFrame():
        return readSynced(_that.seenSeq, _that.seenAgents);
      case AgentPulseFrame():
        return agentPulse(_that.agentId, _that.kind, _that.label, _that.progress);
      case UnknownFrame():
        return unknown();
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>({
    TResult? Function(
      @SeqConverter() Seq headSeq,
      String epoch,
      @TimestampConverter() DateTime serverTime,
      int heartbeatS,
    )?
    hello,
    TResult? Function(@JsonKey(unknownEnumValue: ResetReason.unknown) ResetReason reason)? reset,
    TResult? Function()? ping,
    TResult? Function()? pong,
    TResult? Function(
      @JsonKey(unknownEnumValue: PresenceState.unknown) PresenceState state,
      @JsonKey(includeIfNull: false) String? agentId,
    )?
    presence,
    TResult? Function(@SeqConverter() Seq seq)? ack,
    TResult? Function(@NullableSeqConverter() Seq? seenSeq, @TimestampMapConverter() Map<String, DateTime> seenAgents)?
    readSynced,
    TResult? Function(
      String agentId,
      @JsonKey(unknownEnumValue: PulseKind.unknown) PulseKind kind,
      String label,
      @JsonKey(includeIfNull: false) int? progress,
    )?
    agentPulse,
    TResult? Function()? unknown,
  }) {
    final _that = this;
    switch (_that) {
      case HelloFrame() when hello != null:
        return hello(_that.headSeq, _that.epoch, _that.serverTime, _that.heartbeatS);
      case ResetFrame() when reset != null:
        return reset(_that.reason);
      case PingFrame() when ping != null:
        return ping();
      case PongFrame() when pong != null:
        return pong();
      case PresenceFrame() when presence != null:
        return presence(_that.state, _that.agentId);
      case AckFrame() when ack != null:
        return ack(_that.seq);
      case ReadSyncedFrame() when readSynced != null:
        return readSynced(_that.seenSeq, _that.seenAgents);
      case AgentPulseFrame() when agentPulse != null:
        return agentPulse(_that.agentId, _that.kind, _that.label, _that.progress);
      case UnknownFrame() when unknown != null:
        return unknown();
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class HelloFrame implements ControlFrame {
  const HelloFrame({
    @SeqConverter() required this.headSeq,
    required this.epoch,
    @TimestampConverter() required this.serverTime,
    required this.heartbeatS,
    String? $type,
  }) : $type = $type ?? 'hello';
  factory HelloFrame.fromJson(Map<String, dynamic> json) => _$HelloFrameFromJson(json);

  @SeqConverter()
  final Seq headSeq;
  final String epoch;
  @TimestampConverter()
  final DateTime serverTime;
  final int heartbeatS;

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $HelloFrameCopyWith<HelloFrame> get copyWith => _$HelloFrameCopyWithImpl<HelloFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$HelloFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is HelloFrame &&
            (identical(other.headSeq, headSeq) || other.headSeq == headSeq) &&
            (identical(other.epoch, epoch) || other.epoch == epoch) &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.heartbeatS, heartbeatS) || other.heartbeatS == heartbeatS));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, headSeq, epoch, serverTime, heartbeatS);
  }

  @override
  String toString() {
    return 'ControlFrame.hello(headSeq: $headSeq, epoch: $epoch, serverTime: $serverTime, heartbeatS: $heartbeatS)';
  }
}

/// @nodoc
abstract mixin class $HelloFrameCopyWith<$Res> implements $ControlFrameCopyWith<$Res> {
  factory $HelloFrameCopyWith(HelloFrame value, $Res Function(HelloFrame) _then) = _$HelloFrameCopyWithImpl;
  @useResult
  $Res call({@SeqConverter() Seq headSeq, String epoch, @TimestampConverter() DateTime serverTime, int heartbeatS});
}

/// @nodoc
class _$HelloFrameCopyWithImpl<$Res> implements $HelloFrameCopyWith<$Res> {
  _$HelloFrameCopyWithImpl(this._self, this._then);

  final HelloFrame _self;
  final $Res Function(HelloFrame) _then;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? headSeq = null, Object? epoch = null, Object? serverTime = null, Object? heartbeatS = null}) {
    return _then(
      HelloFrame(
        headSeq: null == headSeq
            ? _self.headSeq
            : headSeq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        epoch: null == epoch
            ? _self.epoch
            : epoch // ignore: cast_nullable_to_non_nullable
                  as String,
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        heartbeatS: null == heartbeatS
            ? _self.heartbeatS
            : heartbeatS // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class ResetFrame implements ControlFrame {
  const ResetFrame({@JsonKey(unknownEnumValue: ResetReason.unknown) required this.reason, String? $type})
    : $type = $type ?? 'reset';
  factory ResetFrame.fromJson(Map<String, dynamic> json) => _$ResetFrameFromJson(json);

  @JsonKey(unknownEnumValue: ResetReason.unknown)
  final ResetReason reason;

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ResetFrameCopyWith<ResetFrame> get copyWith => _$ResetFrameCopyWithImpl<ResetFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ResetFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ResetFrame &&
            (identical(other.reason, reason) || other.reason == reason));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, reason);
  }

  @override
  String toString() {
    return 'ControlFrame.reset(reason: $reason)';
  }
}

/// @nodoc
abstract mixin class $ResetFrameCopyWith<$Res> implements $ControlFrameCopyWith<$Res> {
  factory $ResetFrameCopyWith(ResetFrame value, $Res Function(ResetFrame) _then) = _$ResetFrameCopyWithImpl;
  @useResult
  $Res call({@JsonKey(unknownEnumValue: ResetReason.unknown) ResetReason reason});
}

/// @nodoc
class _$ResetFrameCopyWithImpl<$Res> implements $ResetFrameCopyWith<$Res> {
  _$ResetFrameCopyWithImpl(this._self, this._then);

  final ResetFrame _self;
  final $Res Function(ResetFrame) _then;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? reason = null}) {
    return _then(
      ResetFrame(
        reason: null == reason
            ? _self.reason
            : reason // ignore: cast_nullable_to_non_nullable
                  as ResetReason,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class PingFrame implements ControlFrame {
  const PingFrame({String? $type}) : $type = $type ?? 'ping';
  factory PingFrame.fromJson(Map<String, dynamic> json) => _$PingFrameFromJson(json);

  @JsonKey(name: 'type')
  final String $type;

  @override
  Map<String, dynamic> toJson() {
    return _$PingFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is PingFrame);
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'ControlFrame.ping()';
  }
}

/// @nodoc
@JsonSerializable()
class PongFrame implements ControlFrame {
  const PongFrame({String? $type}) : $type = $type ?? 'pong';
  factory PongFrame.fromJson(Map<String, dynamic> json) => _$PongFrameFromJson(json);

  @JsonKey(name: 'type')
  final String $type;

  @override
  Map<String, dynamic> toJson() {
    return _$PongFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is PongFrame);
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'ControlFrame.pong()';
  }
}

/// @nodoc
@JsonSerializable()
class PresenceFrame implements ControlFrame {
  const PresenceFrame({
    @JsonKey(unknownEnumValue: PresenceState.unknown) required this.state,
    @JsonKey(includeIfNull: false) this.agentId,
    String? $type,
  }) : $type = $type ?? 'presence';
  factory PresenceFrame.fromJson(Map<String, dynamic> json) => _$PresenceFrameFromJson(json);

  @JsonKey(unknownEnumValue: PresenceState.unknown)
  final PresenceState state;
  @JsonKey(includeIfNull: false)
  final String? agentId;

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PresenceFrameCopyWith<PresenceFrame> get copyWith => _$PresenceFrameCopyWithImpl<PresenceFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PresenceFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PresenceFrame &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.agentId, agentId) || other.agentId == agentId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, state, agentId);
  }

  @override
  String toString() {
    return 'ControlFrame.presence(state: $state, agentId: $agentId)';
  }
}

/// @nodoc
abstract mixin class $PresenceFrameCopyWith<$Res> implements $ControlFrameCopyWith<$Res> {
  factory $PresenceFrameCopyWith(PresenceFrame value, $Res Function(PresenceFrame) _then) = _$PresenceFrameCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: PresenceState.unknown) PresenceState state,
    @JsonKey(includeIfNull: false) String? agentId,
  });
}

/// @nodoc
class _$PresenceFrameCopyWithImpl<$Res> implements $PresenceFrameCopyWith<$Res> {
  _$PresenceFrameCopyWithImpl(this._self, this._then);

  final PresenceFrame _self;
  final $Res Function(PresenceFrame) _then;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? state = null, Object? agentId = freezed}) {
    return _then(
      PresenceFrame(
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as PresenceState,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class AckFrame implements ControlFrame {
  const AckFrame({@SeqConverter() required this.seq, String? $type}) : $type = $type ?? 'ack';
  factory AckFrame.fromJson(Map<String, dynamic> json) => _$AckFrameFromJson(json);

  @SeqConverter()
  final Seq seq;

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AckFrameCopyWith<AckFrame> get copyWith => _$AckFrameCopyWithImpl<AckFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AckFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is AckFrame && (identical(other.seq, seq) || other.seq == seq));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, seq);
  }

  @override
  String toString() {
    return 'ControlFrame.ack(seq: $seq)';
  }
}

/// @nodoc
abstract mixin class $AckFrameCopyWith<$Res> implements $ControlFrameCopyWith<$Res> {
  factory $AckFrameCopyWith(AckFrame value, $Res Function(AckFrame) _then) = _$AckFrameCopyWithImpl;
  @useResult
  $Res call({@SeqConverter() Seq seq});
}

/// @nodoc
class _$AckFrameCopyWithImpl<$Res> implements $AckFrameCopyWith<$Res> {
  _$AckFrameCopyWithImpl(this._self, this._then);

  final AckFrame _self;
  final $Res Function(AckFrame) _then;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? seq = null}) {
    return _then(
      AckFrame(
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class ReadSyncedFrame implements ControlFrame {
  const ReadSyncedFrame({
    @NullableSeqConverter() this.seenSeq,
    @TimestampMapConverter() Map<String, DateTime> seenAgents = const <String, DateTime>{},
    String? $type,
  }) : _seenAgents = seenAgents,
       $type = $type ?? 'read.synced';
  factory ReadSyncedFrame.fromJson(Map<String, dynamic> json) => _$ReadSyncedFrameFromJson(json);

  @NullableSeqConverter()
  final Seq? seenSeq;
  final Map<String, DateTime> _seenAgents;
  @JsonKey()
  @TimestampMapConverter()
  Map<String, DateTime> get seenAgents {
    if (_seenAgents is EqualUnmodifiableMapView) return _seenAgents;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableMapView(_seenAgents);
  }

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ReadSyncedFrameCopyWith<ReadSyncedFrame> get copyWith =>
      _$ReadSyncedFrameCopyWithImpl<ReadSyncedFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ReadSyncedFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ReadSyncedFrame &&
            (identical(other.seenSeq, seenSeq) || other.seenSeq == seenSeq) &&
            const DeepCollectionEquality().equals(other.seenAgents, _seenAgents));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, seenSeq, const DeepCollectionEquality().hash(_seenAgents));
  }

  @override
  String toString() {
    return 'ControlFrame.readSynced(seenSeq: $seenSeq, seenAgents: $seenAgents)';
  }
}

/// @nodoc
abstract mixin class $ReadSyncedFrameCopyWith<$Res> implements $ControlFrameCopyWith<$Res> {
  factory $ReadSyncedFrameCopyWith(ReadSyncedFrame value, $Res Function(ReadSyncedFrame) _then) =
      _$ReadSyncedFrameCopyWithImpl;
  @useResult
  $Res call({@NullableSeqConverter() Seq? seenSeq, @TimestampMapConverter() Map<String, DateTime> seenAgents});
}

/// @nodoc
class _$ReadSyncedFrameCopyWithImpl<$Res> implements $ReadSyncedFrameCopyWith<$Res> {
  _$ReadSyncedFrameCopyWithImpl(this._self, this._then);

  final ReadSyncedFrame _self;
  final $Res Function(ReadSyncedFrame) _then;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? seenSeq = freezed, Object? seenAgents = null}) {
    return _then(
      ReadSyncedFrame(
        seenSeq: freezed == seenSeq
            ? _self.seenSeq
            : seenSeq // ignore: cast_nullable_to_non_nullable
                  as Seq?,
        seenAgents: null == seenAgents
            ? _self._seenAgents
            : seenAgents // ignore: cast_nullable_to_non_nullable
                  as Map<String, DateTime>,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class AgentPulseFrame implements ControlFrame {
  const AgentPulseFrame({
    required this.agentId,
    @JsonKey(unknownEnumValue: PulseKind.unknown) required this.kind,
    required this.label,
    @JsonKey(includeIfNull: false) this.progress,
    String? $type,
  }) : $type = $type ?? 'agent.pulse';
  factory AgentPulseFrame.fromJson(Map<String, dynamic> json) => _$AgentPulseFrameFromJson(json);

  final String agentId;
  @JsonKey(unknownEnumValue: PulseKind.unknown)
  final PulseKind kind;
  final String label;
  @JsonKey(includeIfNull: false)
  final int? progress;

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentPulseFrameCopyWith<AgentPulseFrame> get copyWith =>
      _$AgentPulseFrameCopyWithImpl<AgentPulseFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentPulseFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentPulseFrame &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.label, label) || other.label == label) &&
            (identical(other.progress, progress) || other.progress == progress));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agentId, kind, label, progress);
  }

  @override
  String toString() {
    return 'ControlFrame.agentPulse(agentId: $agentId, kind: $kind, label: $label, progress: $progress)';
  }
}

/// @nodoc
abstract mixin class $AgentPulseFrameCopyWith<$Res> implements $ControlFrameCopyWith<$Res> {
  factory $AgentPulseFrameCopyWith(AgentPulseFrame value, $Res Function(AgentPulseFrame) _then) =
      _$AgentPulseFrameCopyWithImpl;
  @useResult
  $Res call({
    String agentId,
    @JsonKey(unknownEnumValue: PulseKind.unknown) PulseKind kind,
    String label,
    @JsonKey(includeIfNull: false) int? progress,
  });
}

/// @nodoc
class _$AgentPulseFrameCopyWithImpl<$Res> implements $AgentPulseFrameCopyWith<$Res> {
  _$AgentPulseFrameCopyWithImpl(this._self, this._then);

  final AgentPulseFrame _self;
  final $Res Function(AgentPulseFrame) _then;

  /// Create a copy of ControlFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? agentId = null, Object? kind = null, Object? label = null, Object? progress = freezed}) {
    return _then(
      AgentPulseFrame(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as PulseKind,
        label: null == label
            ? _self.label
            : label // ignore: cast_nullable_to_non_nullable
                  as String,
        progress: freezed == progress
            ? _self.progress
            : progress // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class UnknownFrame implements ControlFrame {
  const UnknownFrame({String? $type}) : $type = $type ?? 'unknown';
  factory UnknownFrame.fromJson(Map<String, dynamic> json) => _$UnknownFrameFromJson(json);

  @JsonKey(name: 'type')
  final String $type;

  @override
  Map<String, dynamic> toJson() {
    return _$UnknownFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is UnknownFrame);
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'ControlFrame.unknown()';
  }
}
