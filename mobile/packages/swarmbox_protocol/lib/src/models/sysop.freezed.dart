// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'sysop.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Sysop {
  /// Its process is running.
  bool get up;
  @JsonKey(unknownEnumValue: BusState.unknown)
  BusState get bus;
  @JsonKey(unknownEnumValue: SysopState.unknown)
  SysopState get state;

  /// One line of what it is doing.
  String get sentence;
  @JsonKey(unknownEnumValue: Autonomy.unknown)
  Autonomy get autonomy;
  int get queueLen;

  /// The last goals, oldest first (at most 15).
  List<Goal> get goals;

  /// Create a copy of Sysop
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopCopyWith<Sysop> get copyWith => _$SysopCopyWithImpl<Sysop>(this as Sysop, _$identity);

  /// Serializes this Sysop to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Sysop;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Sysop &&
            (identical(other.up, _this.up) || other.up == _this.up) &&
            (identical(other.bus, _this.bus) || other.bus == _this.bus) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.sentence, _this.sentence) || other.sentence == _this.sentence) &&
            (identical(other.autonomy, _this.autonomy) || other.autonomy == _this.autonomy) &&
            (identical(other.queueLen, _this.queueLen) || other.queueLen == _this.queueLen) &&
            const DeepCollectionEquality().equals(other.goals, _this.goals));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Sysop;
    return Object.hash(
      runtimeType,
      _this.up,
      _this.bus,
      _this.state,
      _this.sentence,
      _this.autonomy,
      _this.queueLen,
      const DeepCollectionEquality().hash(_this.goals),
    );
  }

  @override
  String toString() {
    final _this = this as Sysop;
    return 'Sysop(up: ${_this.up}, bus: ${_this.bus}, state: ${_this.state}, sentence: ${_this.sentence}, autonomy: ${_this.autonomy}, queueLen: ${_this.queueLen}, goals: ${_this.goals})';
  }
}

/// @nodoc
abstract mixin class $SysopCopyWith<$Res> {
  factory $SysopCopyWith(Sysop value, $Res Function(Sysop) _then) = _$SysopCopyWithImpl;
  @useResult
  $Res call({
    bool up,
    @JsonKey(unknownEnumValue: BusState.unknown) BusState bus,
    @JsonKey(unknownEnumValue: SysopState.unknown) SysopState state,
    String sentence,
    @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
    int queueLen,
    List<Goal> goals,
  });
}

/// @nodoc
class _$SysopCopyWithImpl<$Res> implements $SysopCopyWith<$Res> {
  _$SysopCopyWithImpl(this._self, this._then);

  final Sysop _self;
  final $Res Function(Sysop) _then;

  /// Create a copy of Sysop
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? up = null,
    Object? bus = null,
    Object? state = null,
    Object? sentence = null,
    Object? autonomy = null,
    Object? queueLen = null,
    Object? goals = null,
  }) {
    return _then(
      Sysop(
        up: null == up
            ? _self.up
            : up // ignore: cast_nullable_to_non_nullable
                  as bool,
        bus: null == bus
            ? _self.bus
            : bus // ignore: cast_nullable_to_non_nullable
                  as BusState,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as SysopState,
        sentence: null == sentence
            ? _self.sentence
            : sentence // ignore: cast_nullable_to_non_nullable
                  as String,
        autonomy: null == autonomy
            ? _self.autonomy
            : autonomy // ignore: cast_nullable_to_non_nullable
                  as Autonomy,
        queueLen: null == queueLen
            ? _self.queueLen
            : queueLen // ignore: cast_nullable_to_non_nullable
                  as int,
        goals: null == goals
            ? _self.goals
            : goals // ignore: cast_nullable_to_non_nullable
                  as List<Goal>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Sysop].
extension SysopPatterns on Sysop {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Sysop value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Sysop() when $default != null:
        return $default(_that);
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
  TResult map<TResult extends Object?>(TResult Function(_Sysop value) $default) {
    final _that = this;
    switch (_that) {
      case _Sysop():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Sysop value)? $default) {
    final _that = this;
    switch (_that) {
      case _Sysop() when $default != null:
        return $default(_that);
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
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      bool up,
      @JsonKey(unknownEnumValue: BusState.unknown) BusState bus,
      @JsonKey(unknownEnumValue: SysopState.unknown) SysopState state,
      String sentence,
      @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
      int queueLen,
      List<Goal> goals,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Sysop() when $default != null:
        return $default(_that.up, _that.bus, _that.state, _that.sentence, _that.autonomy, _that.queueLen, _that.goals);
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
  TResult when<TResult extends Object?>(
    TResult Function(
      bool up,
      @JsonKey(unknownEnumValue: BusState.unknown) BusState bus,
      @JsonKey(unknownEnumValue: SysopState.unknown) SysopState state,
      String sentence,
      @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
      int queueLen,
      List<Goal> goals,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Sysop():
        return $default(_that.up, _that.bus, _that.state, _that.sentence, _that.autonomy, _that.queueLen, _that.goals);
      case _:
        throw StateError('Unexpected subclass');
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
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      bool up,
      @JsonKey(unknownEnumValue: BusState.unknown) BusState bus,
      @JsonKey(unknownEnumValue: SysopState.unknown) SysopState state,
      String sentence,
      @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
      int queueLen,
      List<Goal> goals,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Sysop() when $default != null:
        return $default(_that.up, _that.bus, _that.state, _that.sentence, _that.autonomy, _that.queueLen, _that.goals);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Sysop implements Sysop {
  const _Sysop({
    required this.up,
    @JsonKey(unknownEnumValue: BusState.unknown) required this.bus,
    @JsonKey(unknownEnumValue: SysopState.unknown) required this.state,
    required this.sentence,
    @JsonKey(unknownEnumValue: Autonomy.unknown) required this.autonomy,
    required this.queueLen,
    List<Goal> goals = const <Goal>[],
  }) : _goals = goals;
  factory _Sysop.fromJson(Map<String, dynamic> json) => _$SysopFromJson(json);

  /// Its process is running.
  @override
  final bool up;
  @override
  @JsonKey(unknownEnumValue: BusState.unknown)
  final BusState bus;
  @override
  @JsonKey(unknownEnumValue: SysopState.unknown)
  final SysopState state;

  /// One line of what it is doing.
  @override
  final String sentence;
  @override
  @JsonKey(unknownEnumValue: Autonomy.unknown)
  final Autonomy autonomy;
  @override
  final int queueLen;

  /// The last goals, oldest first (at most 15).
  final List<Goal> _goals;

  /// The last goals, oldest first (at most 15).
  @override
  @JsonKey()
  List<Goal> get goals {
    if (_goals is EqualUnmodifiableListView) return _goals;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_goals);
  }

  /// Create a copy of Sysop
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SysopCopyWith<_Sysop> get copyWith => __$SysopCopyWithImpl<_Sysop>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SysopToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Sysop &&
            (identical(other.up, up) || other.up == up) &&
            (identical(other.bus, bus) || other.bus == bus) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.sentence, sentence) || other.sentence == sentence) &&
            (identical(other.autonomy, autonomy) || other.autonomy == autonomy) &&
            (identical(other.queueLen, queueLen) || other.queueLen == queueLen) &&
            const DeepCollectionEquality().equals(other.goals, _goals));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      up,
      bus,
      state,
      sentence,
      autonomy,
      queueLen,
      const DeepCollectionEquality().hash(_goals),
    );
  }

  @override
  String toString() {
    return 'Sysop(up: $up, bus: $bus, state: $state, sentence: $sentence, autonomy: $autonomy, queueLen: $queueLen, goals: $goals)';
  }
}

/// @nodoc
abstract mixin class _$SysopCopyWith<$Res> implements $SysopCopyWith<$Res> {
  factory _$SysopCopyWith(_Sysop value, $Res Function(_Sysop) _then) = __$SysopCopyWithImpl;
  @override
  @useResult
  $Res call({
    bool up,
    @JsonKey(unknownEnumValue: BusState.unknown) BusState bus,
    @JsonKey(unknownEnumValue: SysopState.unknown) SysopState state,
    String sentence,
    @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
    int queueLen,
    List<Goal> goals,
  });
}

/// @nodoc
class __$SysopCopyWithImpl<$Res> implements _$SysopCopyWith<$Res> {
  __$SysopCopyWithImpl(this._self, this._then);

  final _Sysop _self;
  final $Res Function(_Sysop) _then;

  /// Create a copy of Sysop
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? up = null,
    Object? bus = null,
    Object? state = null,
    Object? sentence = null,
    Object? autonomy = null,
    Object? queueLen = null,
    Object? goals = null,
  }) {
    return _then(
      _Sysop(
        up: null == up
            ? _self.up
            : up // ignore: cast_nullable_to_non_nullable
                  as bool,
        bus: null == bus
            ? _self.bus
            : bus // ignore: cast_nullable_to_non_nullable
                  as BusState,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as SysopState,
        sentence: null == sentence
            ? _self.sentence
            : sentence // ignore: cast_nullable_to_non_nullable
                  as String,
        autonomy: null == autonomy
            ? _self.autonomy
            : autonomy // ignore: cast_nullable_to_non_nullable
                  as Autonomy,
        queueLen: null == queueLen
            ? _self.queueLen
            : queueLen // ignore: cast_nullable_to_non_nullable
                  as int,
        goals: null == goals
            ? _self._goals
            : goals // ignore: cast_nullable_to_non_nullable
                  as List<Goal>,
      ),
    );
  }
}
