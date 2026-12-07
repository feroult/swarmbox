// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'goal.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Goal {
  String get goalId;

  /// Made on the phone for a goal it sent, so the optimistic record and the box's merge.
  String? get clientId;
  String get text;
  @JsonKey(unknownEnumValue: GoalSource.unknown)
  GoalSource get source;

  /// The tab the goal names (point, then speak).
  String? get targetAgentId;
  String? get automationId;

  /// A timer run (1.15): the name of its schedule or trigger; absent on any other goal and from an older box.
  @JsonKey(includeIfNull: false)
  String? get automationName;

  /// A timer run (1.15): which run of its automation this is, from 1.
  @JsonKey(includeIfNull: false)
  int? get automationRun;
  @JsonKey(unknownEnumValue: GoalState.unknown)
  GoalState get state;
  @TimestampConverter()
  DateTime get createdAt;
  @NullableTimestampConverter()
  DateTime? get endedAt;

  /// The sysop's last words on it.
  String? get reply;

  /// 1.16: why a failed goal failed; absent on any other goal, on a failure without a code and from an older box.
  @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown)
  GoalErrorCode? get errorCode;

  /// 1.17: when the sysop's model has quota again, beside [GoalErrorCode.brainQuota] only.
  @JsonKey(includeIfNull: false)
  @NullableTimestampConverter()
  DateTime? get errorUntil;

  /// A timer run (1.15) that ended with nothing new: one short line, not a message for the user. Absent on any other goal.
  @JsonKey(includeIfNull: false)
  bool? get quiet;

  /// A timer run (1.16) that ran late, after the sysop was down past its time. Absent on any other goal.
  @JsonKey(includeIfNull: false)
  bool? get late;

  /// Oldest first.
  List<Step> get steps;

  /// Create a copy of Goal
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalCopyWith<Goal> get copyWith => _$GoalCopyWithImpl<Goal>(this as Goal, _$identity);

  /// Serializes this Goal to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Goal;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Goal &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId) &&
            (identical(other.clientId, _this.clientId) || other.clientId == _this.clientId) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.source, _this.source) || other.source == _this.source) &&
            (identical(other.targetAgentId, _this.targetAgentId) || other.targetAgentId == _this.targetAgentId) &&
            (identical(other.automationId, _this.automationId) || other.automationId == _this.automationId) &&
            (identical(other.automationName, _this.automationName) || other.automationName == _this.automationName) &&
            (identical(other.automationRun, _this.automationRun) || other.automationRun == _this.automationRun) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt) &&
            (identical(other.endedAt, _this.endedAt) || other.endedAt == _this.endedAt) &&
            (identical(other.reply, _this.reply) || other.reply == _this.reply) &&
            (identical(other.errorCode, _this.errorCode) || other.errorCode == _this.errorCode) &&
            (identical(other.errorUntil, _this.errorUntil) || other.errorUntil == _this.errorUntil) &&
            (identical(other.quiet, _this.quiet) || other.quiet == _this.quiet) &&
            (identical(other.late, _this.late) || other.late == _this.late) &&
            const DeepCollectionEquality().equals(other.steps, _this.steps));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Goal;
    return Object.hash(
      runtimeType,
      _this.goalId,
      _this.clientId,
      _this.text,
      _this.source,
      _this.targetAgentId,
      _this.automationId,
      _this.automationName,
      _this.automationRun,
      _this.state,
      _this.createdAt,
      _this.endedAt,
      _this.reply,
      _this.errorCode,
      _this.errorUntil,
      _this.quiet,
      _this.late,
      const DeepCollectionEquality().hash(_this.steps),
    );
  }

  @override
  String toString() {
    final _this = this as Goal;
    return 'Goal(goalId: ${_this.goalId}, clientId: ${_this.clientId}, text: ${_this.text}, source: ${_this.source}, targetAgentId: ${_this.targetAgentId}, automationId: ${_this.automationId}, automationName: ${_this.automationName}, automationRun: ${_this.automationRun}, state: ${_this.state}, createdAt: ${_this.createdAt}, endedAt: ${_this.endedAt}, reply: ${_this.reply}, errorCode: ${_this.errorCode}, errorUntil: ${_this.errorUntil}, quiet: ${_this.quiet}, late: ${_this.late}, steps: ${_this.steps})';
  }
}

/// @nodoc
abstract mixin class $GoalCopyWith<$Res> {
  factory $GoalCopyWith(Goal value, $Res Function(Goal) _then) = _$GoalCopyWithImpl;
  @useResult
  $Res call({
    String goalId,
    String? clientId,
    String text,
    @JsonKey(unknownEnumValue: GoalSource.unknown) GoalSource source,
    String? targetAgentId,
    String? automationId,
    @JsonKey(includeIfNull: false) String? automationName,
    @JsonKey(includeIfNull: false) int? automationRun,
    @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
    @TimestampConverter() DateTime createdAt,
    @NullableTimestampConverter() DateTime? endedAt,
    String? reply,
    @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
    @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
    @JsonKey(includeIfNull: false) bool? quiet,
    @JsonKey(includeIfNull: false) bool? late,
    List<Step> steps,
  });
}

/// @nodoc
class _$GoalCopyWithImpl<$Res> implements $GoalCopyWith<$Res> {
  _$GoalCopyWithImpl(this._self, this._then);

  final Goal _self;
  final $Res Function(Goal) _then;

  /// Create a copy of Goal
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? goalId = null,
    Object? clientId = freezed,
    Object? text = null,
    Object? source = null,
    Object? targetAgentId = freezed,
    Object? automationId = freezed,
    Object? automationName = freezed,
    Object? automationRun = freezed,
    Object? state = null,
    Object? createdAt = null,
    Object? endedAt = freezed,
    Object? reply = freezed,
    Object? errorCode = freezed,
    Object? errorUntil = freezed,
    Object? quiet = freezed,
    Object? late = freezed,
    Object? steps = null,
  }) {
    return _then(
      Goal(
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        clientId: freezed == clientId
            ? _self.clientId
            : clientId // ignore: cast_nullable_to_non_nullable
                  as String?,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as GoalSource,
        targetAgentId: freezed == targetAgentId
            ? _self.targetAgentId
            : targetAgentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        automationId: freezed == automationId
            ? _self.automationId
            : automationId // ignore: cast_nullable_to_non_nullable
                  as String?,
        automationName: freezed == automationName
            ? _self.automationName
            : automationName // ignore: cast_nullable_to_non_nullable
                  as String?,
        automationRun: freezed == automationRun
            ? _self.automationRun
            : automationRun // ignore: cast_nullable_to_non_nullable
                  as int?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as GoalState,
        createdAt: null == createdAt
            ? _self.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        endedAt: freezed == endedAt
            ? _self.endedAt
            : endedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        reply: freezed == reply
            ? _self.reply
            : reply // ignore: cast_nullable_to_non_nullable
                  as String?,
        errorCode: freezed == errorCode
            ? _self.errorCode
            : errorCode // ignore: cast_nullable_to_non_nullable
                  as GoalErrorCode?,
        errorUntil: freezed == errorUntil
            ? _self.errorUntil
            : errorUntil // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        quiet: freezed == quiet
            ? _self.quiet
            : quiet // ignore: cast_nullable_to_non_nullable
                  as bool?,
        late: freezed == late
            ? _self.late
            : late // ignore: cast_nullable_to_non_nullable
                  as bool?,
        steps: null == steps
            ? _self.steps
            : steps // ignore: cast_nullable_to_non_nullable
                  as List<Step>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Goal].
extension GoalPatterns on Goal {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Goal value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Goal() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Goal value) $default) {
    final _that = this;
    switch (_that) {
      case _Goal():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Goal value)? $default) {
    final _that = this;
    switch (_that) {
      case _Goal() when $default != null:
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
      String goalId,
      String? clientId,
      String text,
      @JsonKey(unknownEnumValue: GoalSource.unknown) GoalSource source,
      String? targetAgentId,
      String? automationId,
      @JsonKey(includeIfNull: false) String? automationName,
      @JsonKey(includeIfNull: false) int? automationRun,
      @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
      @TimestampConverter() DateTime createdAt,
      @NullableTimestampConverter() DateTime? endedAt,
      String? reply,
      @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
      @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
      @JsonKey(includeIfNull: false) bool? quiet,
      @JsonKey(includeIfNull: false) bool? late,
      List<Step> steps,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Goal() when $default != null:
        return $default(
          _that.goalId,
          _that.clientId,
          _that.text,
          _that.source,
          _that.targetAgentId,
          _that.automationId,
          _that.automationName,
          _that.automationRun,
          _that.state,
          _that.createdAt,
          _that.endedAt,
          _that.reply,
          _that.errorCode,
          _that.errorUntil,
          _that.quiet,
          _that.late,
          _that.steps,
        );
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
      String goalId,
      String? clientId,
      String text,
      @JsonKey(unknownEnumValue: GoalSource.unknown) GoalSource source,
      String? targetAgentId,
      String? automationId,
      @JsonKey(includeIfNull: false) String? automationName,
      @JsonKey(includeIfNull: false) int? automationRun,
      @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
      @TimestampConverter() DateTime createdAt,
      @NullableTimestampConverter() DateTime? endedAt,
      String? reply,
      @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
      @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
      @JsonKey(includeIfNull: false) bool? quiet,
      @JsonKey(includeIfNull: false) bool? late,
      List<Step> steps,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Goal():
        return $default(
          _that.goalId,
          _that.clientId,
          _that.text,
          _that.source,
          _that.targetAgentId,
          _that.automationId,
          _that.automationName,
          _that.automationRun,
          _that.state,
          _that.createdAt,
          _that.endedAt,
          _that.reply,
          _that.errorCode,
          _that.errorUntil,
          _that.quiet,
          _that.late,
          _that.steps,
        );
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
      String goalId,
      String? clientId,
      String text,
      @JsonKey(unknownEnumValue: GoalSource.unknown) GoalSource source,
      String? targetAgentId,
      String? automationId,
      @JsonKey(includeIfNull: false) String? automationName,
      @JsonKey(includeIfNull: false) int? automationRun,
      @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
      @TimestampConverter() DateTime createdAt,
      @NullableTimestampConverter() DateTime? endedAt,
      String? reply,
      @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
      @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
      @JsonKey(includeIfNull: false) bool? quiet,
      @JsonKey(includeIfNull: false) bool? late,
      List<Step> steps,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Goal() when $default != null:
        return $default(
          _that.goalId,
          _that.clientId,
          _that.text,
          _that.source,
          _that.targetAgentId,
          _that.automationId,
          _that.automationName,
          _that.automationRun,
          _that.state,
          _that.createdAt,
          _that.endedAt,
          _that.reply,
          _that.errorCode,
          _that.errorUntil,
          _that.quiet,
          _that.late,
          _that.steps,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Goal extends Goal {
  const _Goal({
    required this.goalId,
    this.clientId,
    required this.text,
    @JsonKey(unknownEnumValue: GoalSource.unknown) required this.source,
    this.targetAgentId,
    this.automationId,
    @JsonKey(includeIfNull: false) this.automationName,
    @JsonKey(includeIfNull: false) this.automationRun,
    @JsonKey(unknownEnumValue: GoalState.unknown) required this.state,
    @TimestampConverter() required this.createdAt,
    @NullableTimestampConverter() this.endedAt,
    this.reply,
    @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) this.errorCode,
    @JsonKey(includeIfNull: false) @NullableTimestampConverter() this.errorUntil,
    @JsonKey(includeIfNull: false) this.quiet,
    @JsonKey(includeIfNull: false) this.late,
    List<Step> steps = const <Step>[],
  }) : _steps = steps,
       super._();
  factory _Goal.fromJson(Map<String, dynamic> json) => _$GoalFromJson(json);

  @override
  final String goalId;

  /// Made on the phone for a goal it sent, so the optimistic record and the box's merge.
  @override
  final String? clientId;
  @override
  final String text;
  @override
  @JsonKey(unknownEnumValue: GoalSource.unknown)
  final GoalSource source;

  /// The tab the goal names (point, then speak).
  @override
  final String? targetAgentId;
  @override
  final String? automationId;

  /// A timer run (1.15): the name of its schedule or trigger; absent on any other goal and from an older box.
  @override
  @JsonKey(includeIfNull: false)
  final String? automationName;

  /// A timer run (1.15): which run of its automation this is, from 1.
  @override
  @JsonKey(includeIfNull: false)
  final int? automationRun;
  @override
  @JsonKey(unknownEnumValue: GoalState.unknown)
  final GoalState state;
  @override
  @TimestampConverter()
  final DateTime createdAt;
  @override
  @NullableTimestampConverter()
  final DateTime? endedAt;

  /// The sysop's last words on it.
  @override
  final String? reply;

  /// 1.16: why a failed goal failed; absent on any other goal, on a failure without a code and from an older box.
  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown)
  final GoalErrorCode? errorCode;

  /// 1.17: when the sysop's model has quota again, beside [GoalErrorCode.brainQuota] only.
  @override
  @JsonKey(includeIfNull: false)
  @NullableTimestampConverter()
  final DateTime? errorUntil;

  /// A timer run (1.15) that ended with nothing new: one short line, not a message for the user. Absent on any other goal.
  @override
  @JsonKey(includeIfNull: false)
  final bool? quiet;

  /// A timer run (1.16) that ran late, after the sysop was down past its time. Absent on any other goal.
  @override
  @JsonKey(includeIfNull: false)
  final bool? late;

  /// Oldest first.
  final List<Step> _steps;

  /// Oldest first.
  @override
  @JsonKey()
  List<Step> get steps {
    if (_steps is EqualUnmodifiableListView) return _steps;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_steps);
  }

  /// Create a copy of Goal
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$GoalCopyWith<_Goal> get copyWith => __$GoalCopyWithImpl<_Goal>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$GoalToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Goal &&
            (identical(other.goalId, goalId) || other.goalId == goalId) &&
            (identical(other.clientId, clientId) || other.clientId == clientId) &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.source, source) || other.source == source) &&
            (identical(other.targetAgentId, targetAgentId) || other.targetAgentId == targetAgentId) &&
            (identical(other.automationId, automationId) || other.automationId == automationId) &&
            (identical(other.automationName, automationName) || other.automationName == automationName) &&
            (identical(other.automationRun, automationRun) || other.automationRun == automationRun) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.createdAt, createdAt) || other.createdAt == createdAt) &&
            (identical(other.endedAt, endedAt) || other.endedAt == endedAt) &&
            (identical(other.reply, reply) || other.reply == reply) &&
            (identical(other.errorCode, errorCode) || other.errorCode == errorCode) &&
            (identical(other.errorUntil, errorUntil) || other.errorUntil == errorUntil) &&
            (identical(other.quiet, quiet) || other.quiet == quiet) &&
            (identical(other.late, late) || other.late == late) &&
            const DeepCollectionEquality().equals(other.steps, _steps));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      goalId,
      clientId,
      text,
      source,
      targetAgentId,
      automationId,
      automationName,
      automationRun,
      state,
      createdAt,
      endedAt,
      reply,
      errorCode,
      errorUntil,
      quiet,
      late,
      const DeepCollectionEquality().hash(_steps),
    );
  }

  @override
  String toString() {
    return 'Goal(goalId: $goalId, clientId: $clientId, text: $text, source: $source, targetAgentId: $targetAgentId, automationId: $automationId, automationName: $automationName, automationRun: $automationRun, state: $state, createdAt: $createdAt, endedAt: $endedAt, reply: $reply, errorCode: $errorCode, errorUntil: $errorUntil, quiet: $quiet, late: $late, steps: $steps)';
  }
}

/// @nodoc
abstract mixin class _$GoalCopyWith<$Res> implements $GoalCopyWith<$Res> {
  factory _$GoalCopyWith(_Goal value, $Res Function(_Goal) _then) = __$GoalCopyWithImpl;
  @override
  @useResult
  $Res call({
    String goalId,
    String? clientId,
    String text,
    @JsonKey(unknownEnumValue: GoalSource.unknown) GoalSource source,
    String? targetAgentId,
    String? automationId,
    @JsonKey(includeIfNull: false) String? automationName,
    @JsonKey(includeIfNull: false) int? automationRun,
    @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
    @TimestampConverter() DateTime createdAt,
    @NullableTimestampConverter() DateTime? endedAt,
    String? reply,
    @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
    @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
    @JsonKey(includeIfNull: false) bool? quiet,
    @JsonKey(includeIfNull: false) bool? late,
    List<Step> steps,
  });
}

/// @nodoc
class __$GoalCopyWithImpl<$Res> implements _$GoalCopyWith<$Res> {
  __$GoalCopyWithImpl(this._self, this._then);

  final _Goal _self;
  final $Res Function(_Goal) _then;

  /// Create a copy of Goal
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? goalId = null,
    Object? clientId = freezed,
    Object? text = null,
    Object? source = null,
    Object? targetAgentId = freezed,
    Object? automationId = freezed,
    Object? automationName = freezed,
    Object? automationRun = freezed,
    Object? state = null,
    Object? createdAt = null,
    Object? endedAt = freezed,
    Object? reply = freezed,
    Object? errorCode = freezed,
    Object? errorUntil = freezed,
    Object? quiet = freezed,
    Object? late = freezed,
    Object? steps = null,
  }) {
    return _then(
      _Goal(
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        clientId: freezed == clientId
            ? _self.clientId
            : clientId // ignore: cast_nullable_to_non_nullable
                  as String?,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as GoalSource,
        targetAgentId: freezed == targetAgentId
            ? _self.targetAgentId
            : targetAgentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        automationId: freezed == automationId
            ? _self.automationId
            : automationId // ignore: cast_nullable_to_non_nullable
                  as String?,
        automationName: freezed == automationName
            ? _self.automationName
            : automationName // ignore: cast_nullable_to_non_nullable
                  as String?,
        automationRun: freezed == automationRun
            ? _self.automationRun
            : automationRun // ignore: cast_nullable_to_non_nullable
                  as int?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as GoalState,
        createdAt: null == createdAt
            ? _self.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        endedAt: freezed == endedAt
            ? _self.endedAt
            : endedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        reply: freezed == reply
            ? _self.reply
            : reply // ignore: cast_nullable_to_non_nullable
                  as String?,
        errorCode: freezed == errorCode
            ? _self.errorCode
            : errorCode // ignore: cast_nullable_to_non_nullable
                  as GoalErrorCode?,
        errorUntil: freezed == errorUntil
            ? _self.errorUntil
            : errorUntil // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        quiet: freezed == quiet
            ? _self.quiet
            : quiet // ignore: cast_nullable_to_non_nullable
                  as bool?,
        late: freezed == late
            ? _self.late
            : late // ignore: cast_nullable_to_non_nullable
                  as bool?,
        steps: null == steps
            ? _self._steps
            : steps // ignore: cast_nullable_to_non_nullable
                  as List<Step>,
      ),
    );
  }
}

/// @nodoc
mixin _$Step {
  String get stepId;
  String get goalId;

  /// The sysop's function (`run`, `read_tab`, …): an open set.
  String get fn;

  /// The action in words, as the Studio shows it.
  String get label;
  String? get agentId;
  @JsonKey(unknownEnumValue: StepState.unknown)
  StepState get state;
  @TimestampConverter()
  DateTime get at;

  /// Create a copy of Step
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $StepCopyWith<Step> get copyWith => _$StepCopyWithImpl<Step>(this as Step, _$identity);

  /// Serializes this Step to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Step;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Step &&
            (identical(other.stepId, _this.stepId) || other.stepId == _this.stepId) &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId) &&
            (identical(other.fn, _this.fn) || other.fn == _this.fn) &&
            (identical(other.label, _this.label) || other.label == _this.label) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.at, _this.at) || other.at == _this.at));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Step;
    return Object.hash(
      runtimeType,
      _this.stepId,
      _this.goalId,
      _this.fn,
      _this.label,
      _this.agentId,
      _this.state,
      _this.at,
    );
  }

  @override
  String toString() {
    final _this = this as Step;
    return 'Step(stepId: ${_this.stepId}, goalId: ${_this.goalId}, fn: ${_this.fn}, label: ${_this.label}, agentId: ${_this.agentId}, state: ${_this.state}, at: ${_this.at})';
  }
}

/// @nodoc
abstract mixin class $StepCopyWith<$Res> {
  factory $StepCopyWith(Step value, $Res Function(Step) _then) = _$StepCopyWithImpl;
  @useResult
  $Res call({
    String stepId,
    String goalId,
    String fn,
    String label,
    String? agentId,
    @JsonKey(unknownEnumValue: StepState.unknown) StepState state,
    @TimestampConverter() DateTime at,
  });
}

/// @nodoc
class _$StepCopyWithImpl<$Res> implements $StepCopyWith<$Res> {
  _$StepCopyWithImpl(this._self, this._then);

  final Step _self;
  final $Res Function(Step) _then;

  /// Create a copy of Step
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? stepId = null,
    Object? goalId = null,
    Object? fn = null,
    Object? label = null,
    Object? agentId = freezed,
    Object? state = null,
    Object? at = null,
  }) {
    return _then(
      Step(
        stepId: null == stepId
            ? _self.stepId
            : stepId // ignore: cast_nullable_to_non_nullable
                  as String,
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        fn: null == fn
            ? _self.fn
            : fn // ignore: cast_nullable_to_non_nullable
                  as String,
        label: null == label
            ? _self.label
            : label // ignore: cast_nullable_to_non_nullable
                  as String,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as StepState,
        at: null == at
            ? _self.at
            : at // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Step].
extension StepPatterns on Step {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Step value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Step() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Step value) $default) {
    final _that = this;
    switch (_that) {
      case _Step():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Step value)? $default) {
    final _that = this;
    switch (_that) {
      case _Step() when $default != null:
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
      String stepId,
      String goalId,
      String fn,
      String label,
      String? agentId,
      @JsonKey(unknownEnumValue: StepState.unknown) StepState state,
      @TimestampConverter() DateTime at,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Step() when $default != null:
        return $default(_that.stepId, _that.goalId, _that.fn, _that.label, _that.agentId, _that.state, _that.at);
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
      String stepId,
      String goalId,
      String fn,
      String label,
      String? agentId,
      @JsonKey(unknownEnumValue: StepState.unknown) StepState state,
      @TimestampConverter() DateTime at,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Step():
        return $default(_that.stepId, _that.goalId, _that.fn, _that.label, _that.agentId, _that.state, _that.at);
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
      String stepId,
      String goalId,
      String fn,
      String label,
      String? agentId,
      @JsonKey(unknownEnumValue: StepState.unknown) StepState state,
      @TimestampConverter() DateTime at,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Step() when $default != null:
        return $default(_that.stepId, _that.goalId, _that.fn, _that.label, _that.agentId, _that.state, _that.at);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Step implements Step {
  const _Step({
    required this.stepId,
    required this.goalId,
    required this.fn,
    required this.label,
    this.agentId,
    @JsonKey(unknownEnumValue: StepState.unknown) required this.state,
    @TimestampConverter() required this.at,
  });
  factory _Step.fromJson(Map<String, dynamic> json) => _$StepFromJson(json);

  @override
  final String stepId;
  @override
  final String goalId;

  /// The sysop's function (`run`, `read_tab`, …): an open set.
  @override
  final String fn;

  /// The action in words, as the Studio shows it.
  @override
  final String label;
  @override
  final String? agentId;
  @override
  @JsonKey(unknownEnumValue: StepState.unknown)
  final StepState state;
  @override
  @TimestampConverter()
  final DateTime at;

  /// Create a copy of Step
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$StepCopyWith<_Step> get copyWith => __$StepCopyWithImpl<_Step>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$StepToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Step &&
            (identical(other.stepId, stepId) || other.stepId == stepId) &&
            (identical(other.goalId, goalId) || other.goalId == goalId) &&
            (identical(other.fn, fn) || other.fn == fn) &&
            (identical(other.label, label) || other.label == label) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.at, at) || other.at == at));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, stepId, goalId, fn, label, agentId, state, at);
  }

  @override
  String toString() {
    return 'Step(stepId: $stepId, goalId: $goalId, fn: $fn, label: $label, agentId: $agentId, state: $state, at: $at)';
  }
}

/// @nodoc
abstract mixin class _$StepCopyWith<$Res> implements $StepCopyWith<$Res> {
  factory _$StepCopyWith(_Step value, $Res Function(_Step) _then) = __$StepCopyWithImpl;
  @override
  @useResult
  $Res call({
    String stepId,
    String goalId,
    String fn,
    String label,
    String? agentId,
    @JsonKey(unknownEnumValue: StepState.unknown) StepState state,
    @TimestampConverter() DateTime at,
  });
}

/// @nodoc
class __$StepCopyWithImpl<$Res> implements _$StepCopyWith<$Res> {
  __$StepCopyWithImpl(this._self, this._then);

  final _Step _self;
  final $Res Function(_Step) _then;

  /// Create a copy of Step
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? stepId = null,
    Object? goalId = null,
    Object? fn = null,
    Object? label = null,
    Object? agentId = freezed,
    Object? state = null,
    Object? at = null,
  }) {
    return _then(
      _Step(
        stepId: null == stepId
            ? _self.stepId
            : stepId // ignore: cast_nullable_to_non_nullable
                  as String,
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        fn: null == fn
            ? _self.fn
            : fn // ignore: cast_nullable_to_non_nullable
                  as String,
        label: null == label
            ? _self.label
            : label // ignore: cast_nullable_to_non_nullable
                  as String,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as StepState,
        at: null == at
            ? _self.at
            : at // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}
