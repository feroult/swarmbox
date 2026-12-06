// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'terminal_frame.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;
TerminalFrame _$TerminalFrameFromJson(Map<String, dynamic> json) {
  switch (json['type']) {
    case 'hello':
      return TerminalHelloFrame.fromJson(json);
    case 'replay':
      return TerminalReplayFrame.fromJson(json);
    case 'size':
      return TerminalSizeFrame.fromJson(json);
    case 'ping':
      return TerminalPingFrame.fromJson(json);
    case 'pong':
      return TerminalPongFrame.fromJson(json);

    default:
      return UnknownTerminalFrame.fromJson(json);
  }
}

/// @nodoc
mixin _$TerminalFrame {
  /// Serializes this TerminalFrame to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is TerminalFrame);
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'TerminalFrame()';
  }
}

/// @nodoc
class $TerminalFrameCopyWith<$Res> {
  $TerminalFrameCopyWith(TerminalFrame _, $Res Function(TerminalFrame) __);
}

/// Adds pattern-matching-related methods to [TerminalFrame].
extension TerminalFramePatterns on TerminalFrame {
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
    TResult Function(TerminalHelloFrame value)? hello,
    TResult Function(TerminalReplayFrame value)? replay,
    TResult Function(TerminalSizeFrame value)? size,
    TResult Function(TerminalPingFrame value)? ping,
    TResult Function(TerminalPongFrame value)? pong,
    TResult Function(UnknownTerminalFrame value)? unknown,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case TerminalHelloFrame() when hello != null:
        return hello(_that);
      case TerminalReplayFrame() when replay != null:
        return replay(_that);
      case TerminalSizeFrame() when size != null:
        return size(_that);
      case TerminalPingFrame() when ping != null:
        return ping(_that);
      case TerminalPongFrame() when pong != null:
        return pong(_that);
      case UnknownTerminalFrame() when unknown != null:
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
    required TResult Function(TerminalHelloFrame value) hello,
    required TResult Function(TerminalReplayFrame value) replay,
    required TResult Function(TerminalSizeFrame value) size,
    required TResult Function(TerminalPingFrame value) ping,
    required TResult Function(TerminalPongFrame value) pong,
    required TResult Function(UnknownTerminalFrame value) unknown,
  }) {
    final _that = this;
    switch (_that) {
      case TerminalHelloFrame():
        return hello(_that);
      case TerminalReplayFrame():
        return replay(_that);
      case TerminalSizeFrame():
        return size(_that);
      case TerminalPingFrame():
        return ping(_that);
      case TerminalPongFrame():
        return pong(_that);
      case UnknownTerminalFrame():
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
    TResult? Function(TerminalHelloFrame value)? hello,
    TResult? Function(TerminalReplayFrame value)? replay,
    TResult? Function(TerminalSizeFrame value)? size,
    TResult? Function(TerminalPingFrame value)? ping,
    TResult? Function(TerminalPongFrame value)? pong,
    TResult? Function(UnknownTerminalFrame value)? unknown,
  }) {
    final _that = this;
    switch (_that) {
      case TerminalHelloFrame() when hello != null:
        return hello(_that);
      case TerminalReplayFrame() when replay != null:
        return replay(_that);
      case TerminalSizeFrame() when size != null:
        return size(_that);
      case TerminalPingFrame() when ping != null:
        return ping(_that);
      case TerminalPongFrame() when pong != null:
        return pong(_that);
      case UnknownTerminalFrame() when unknown != null:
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
    TResult Function(String agentId, int heartbeatS)? hello,
    TResult Function(int cols, int rows, @JsonKey(includeIfNull: false) bool? altScreen)? replay,
    TResult Function(int cols, int rows)? size,
    TResult Function()? ping,
    TResult Function()? pong,
    TResult Function()? unknown,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case TerminalHelloFrame() when hello != null:
        return hello(_that.agentId, _that.heartbeatS);
      case TerminalReplayFrame() when replay != null:
        return replay(_that.cols, _that.rows, _that.altScreen);
      case TerminalSizeFrame() when size != null:
        return size(_that.cols, _that.rows);
      case TerminalPingFrame() when ping != null:
        return ping();
      case TerminalPongFrame() when pong != null:
        return pong();
      case UnknownTerminalFrame() when unknown != null:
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
    required TResult Function(String agentId, int heartbeatS) hello,
    required TResult Function(int cols, int rows, @JsonKey(includeIfNull: false) bool? altScreen) replay,
    required TResult Function(int cols, int rows) size,
    required TResult Function() ping,
    required TResult Function() pong,
    required TResult Function() unknown,
  }) {
    final _that = this;
    switch (_that) {
      case TerminalHelloFrame():
        return hello(_that.agentId, _that.heartbeatS);
      case TerminalReplayFrame():
        return replay(_that.cols, _that.rows, _that.altScreen);
      case TerminalSizeFrame():
        return size(_that.cols, _that.rows);
      case TerminalPingFrame():
        return ping();
      case TerminalPongFrame():
        return pong();
      case UnknownTerminalFrame():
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
    TResult? Function(String agentId, int heartbeatS)? hello,
    TResult? Function(int cols, int rows, @JsonKey(includeIfNull: false) bool? altScreen)? replay,
    TResult? Function(int cols, int rows)? size,
    TResult? Function()? ping,
    TResult? Function()? pong,
    TResult? Function()? unknown,
  }) {
    final _that = this;
    switch (_that) {
      case TerminalHelloFrame() when hello != null:
        return hello(_that.agentId, _that.heartbeatS);
      case TerminalReplayFrame() when replay != null:
        return replay(_that.cols, _that.rows, _that.altScreen);
      case TerminalSizeFrame() when size != null:
        return size(_that.cols, _that.rows);
      case TerminalPingFrame() when ping != null:
        return ping();
      case TerminalPongFrame() when pong != null:
        return pong();
      case UnknownTerminalFrame() when unknown != null:
        return unknown();
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class TerminalHelloFrame implements TerminalFrame {
  const TerminalHelloFrame({required this.agentId, required this.heartbeatS, String? $type}) : $type = $type ?? 'hello';
  factory TerminalHelloFrame.fromJson(Map<String, dynamic> json) => _$TerminalHelloFrameFromJson(json);

  final String agentId;
  final int heartbeatS;

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of TerminalFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $TerminalHelloFrameCopyWith<TerminalHelloFrame> get copyWith =>
      _$TerminalHelloFrameCopyWithImpl<TerminalHelloFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$TerminalHelloFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is TerminalHelloFrame &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.heartbeatS, heartbeatS) || other.heartbeatS == heartbeatS));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agentId, heartbeatS);
  }

  @override
  String toString() {
    return 'TerminalFrame.hello(agentId: $agentId, heartbeatS: $heartbeatS)';
  }
}

/// @nodoc
abstract mixin class $TerminalHelloFrameCopyWith<$Res> implements $TerminalFrameCopyWith<$Res> {
  factory $TerminalHelloFrameCopyWith(TerminalHelloFrame value, $Res Function(TerminalHelloFrame) _then) =
      _$TerminalHelloFrameCopyWithImpl;
  @useResult
  $Res call({String agentId, int heartbeatS});
}

/// @nodoc
class _$TerminalHelloFrameCopyWithImpl<$Res> implements $TerminalHelloFrameCopyWith<$Res> {
  _$TerminalHelloFrameCopyWithImpl(this._self, this._then);

  final TerminalHelloFrame _self;
  final $Res Function(TerminalHelloFrame) _then;

  /// Create a copy of TerminalFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? agentId = null, Object? heartbeatS = null}) {
    return _then(
      TerminalHelloFrame(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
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
class TerminalReplayFrame implements TerminalFrame {
  const TerminalReplayFrame({
    required this.cols,
    required this.rows,
    @JsonKey(includeIfNull: false) this.altScreen,
    String? $type,
  }) : $type = $type ?? 'replay';
  factory TerminalReplayFrame.fromJson(Map<String, dynamic> json) => _$TerminalReplayFrameFromJson(json);

  final int cols;
  final int rows;
  @JsonKey(includeIfNull: false)
  final bool? altScreen;

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of TerminalFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $TerminalReplayFrameCopyWith<TerminalReplayFrame> get copyWith =>
      _$TerminalReplayFrameCopyWithImpl<TerminalReplayFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$TerminalReplayFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is TerminalReplayFrame &&
            (identical(other.cols, cols) || other.cols == cols) &&
            (identical(other.rows, rows) || other.rows == rows) &&
            (identical(other.altScreen, altScreen) || other.altScreen == altScreen));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, cols, rows, altScreen);
  }

  @override
  String toString() {
    return 'TerminalFrame.replay(cols: $cols, rows: $rows, altScreen: $altScreen)';
  }
}

/// @nodoc
abstract mixin class $TerminalReplayFrameCopyWith<$Res> implements $TerminalFrameCopyWith<$Res> {
  factory $TerminalReplayFrameCopyWith(TerminalReplayFrame value, $Res Function(TerminalReplayFrame) _then) =
      _$TerminalReplayFrameCopyWithImpl;
  @useResult
  $Res call({int cols, int rows, @JsonKey(includeIfNull: false) bool? altScreen});
}

/// @nodoc
class _$TerminalReplayFrameCopyWithImpl<$Res> implements $TerminalReplayFrameCopyWith<$Res> {
  _$TerminalReplayFrameCopyWithImpl(this._self, this._then);

  final TerminalReplayFrame _self;
  final $Res Function(TerminalReplayFrame) _then;

  /// Create a copy of TerminalFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? cols = null, Object? rows = null, Object? altScreen = freezed}) {
    return _then(
      TerminalReplayFrame(
        cols: null == cols
            ? _self.cols
            : cols // ignore: cast_nullable_to_non_nullable
                  as int,
        rows: null == rows
            ? _self.rows
            : rows // ignore: cast_nullable_to_non_nullable
                  as int,
        altScreen: freezed == altScreen
            ? _self.altScreen
            : altScreen // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class TerminalSizeFrame implements TerminalFrame {
  const TerminalSizeFrame({required this.cols, required this.rows, String? $type}) : $type = $type ?? 'size';
  factory TerminalSizeFrame.fromJson(Map<String, dynamic> json) => _$TerminalSizeFrameFromJson(json);

  final int cols;
  final int rows;

  @JsonKey(name: 'type')
  final String $type;

  /// Create a copy of TerminalFrame
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $TerminalSizeFrameCopyWith<TerminalSizeFrame> get copyWith =>
      _$TerminalSizeFrameCopyWithImpl<TerminalSizeFrame>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$TerminalSizeFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is TerminalSizeFrame &&
            (identical(other.cols, cols) || other.cols == cols) &&
            (identical(other.rows, rows) || other.rows == rows));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, cols, rows);
  }

  @override
  String toString() {
    return 'TerminalFrame.size(cols: $cols, rows: $rows)';
  }
}

/// @nodoc
abstract mixin class $TerminalSizeFrameCopyWith<$Res> implements $TerminalFrameCopyWith<$Res> {
  factory $TerminalSizeFrameCopyWith(TerminalSizeFrame value, $Res Function(TerminalSizeFrame) _then) =
      _$TerminalSizeFrameCopyWithImpl;
  @useResult
  $Res call({int cols, int rows});
}

/// @nodoc
class _$TerminalSizeFrameCopyWithImpl<$Res> implements $TerminalSizeFrameCopyWith<$Res> {
  _$TerminalSizeFrameCopyWithImpl(this._self, this._then);

  final TerminalSizeFrame _self;
  final $Res Function(TerminalSizeFrame) _then;

  /// Create a copy of TerminalFrame
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? cols = null, Object? rows = null}) {
    return _then(
      TerminalSizeFrame(
        cols: null == cols
            ? _self.cols
            : cols // ignore: cast_nullable_to_non_nullable
                  as int,
        rows: null == rows
            ? _self.rows
            : rows // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class TerminalPingFrame implements TerminalFrame {
  const TerminalPingFrame({String? $type}) : $type = $type ?? 'ping';
  factory TerminalPingFrame.fromJson(Map<String, dynamic> json) => _$TerminalPingFrameFromJson(json);

  @JsonKey(name: 'type')
  final String $type;

  @override
  Map<String, dynamic> toJson() {
    return _$TerminalPingFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is TerminalPingFrame);
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'TerminalFrame.ping()';
  }
}

/// @nodoc
@JsonSerializable()
class TerminalPongFrame implements TerminalFrame {
  const TerminalPongFrame({String? $type}) : $type = $type ?? 'pong';
  factory TerminalPongFrame.fromJson(Map<String, dynamic> json) => _$TerminalPongFrameFromJson(json);

  @JsonKey(name: 'type')
  final String $type;

  @override
  Map<String, dynamic> toJson() {
    return _$TerminalPongFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is TerminalPongFrame);
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'TerminalFrame.pong()';
  }
}

/// @nodoc
@JsonSerializable()
class UnknownTerminalFrame implements TerminalFrame {
  const UnknownTerminalFrame({String? $type}) : $type = $type ?? 'unknown';
  factory UnknownTerminalFrame.fromJson(Map<String, dynamic> json) => _$UnknownTerminalFrameFromJson(json);

  @JsonKey(name: 'type')
  final String $type;

  @override
  Map<String, dynamic> toJson() {
    return _$UnknownTerminalFrameToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is UnknownTerminalFrame);
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'TerminalFrame.unknown()';
  }
}
