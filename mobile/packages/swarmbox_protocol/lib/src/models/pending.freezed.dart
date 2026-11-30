// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'pending.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Approval {
  String get approvalId;
  String get goalId;
  String? get agentId;
  @JsonKey(unknownEnumValue: ApprovalMode.unknown)
  ApprovalMode get mode;
  @JsonKey(unknownEnumValue: Risk.unknown)
  Risk get risk;
  List<String> get reasons;

  /// The kind of action held (`run`, `input`, `close_tab`, …): an open set.
  String get action;

  /// The whole action, exactly: what Allow lets happen.
  String get text;
  @NullableTimestampConverter()
  DateTime? get deadline;
  @JsonKey(unknownEnumValue: ApprovalState.unknown)
  ApprovalState get state;

  /// Create a copy of Approval
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ApprovalCopyWith<Approval> get copyWith => _$ApprovalCopyWithImpl<Approval>(this as Approval, _$identity);

  /// Serializes this Approval to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Approval;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Approval &&
            (identical(other.approvalId, _this.approvalId) || other.approvalId == _this.approvalId) &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.mode, _this.mode) || other.mode == _this.mode) &&
            (identical(other.risk, _this.risk) || other.risk == _this.risk) &&
            const DeepCollectionEquality().equals(other.reasons, _this.reasons) &&
            (identical(other.action, _this.action) || other.action == _this.action) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.deadline, _this.deadline) || other.deadline == _this.deadline) &&
            (identical(other.state, _this.state) || other.state == _this.state));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Approval;
    return Object.hash(
      runtimeType,
      _this.approvalId,
      _this.goalId,
      _this.agentId,
      _this.mode,
      _this.risk,
      const DeepCollectionEquality().hash(_this.reasons),
      _this.action,
      _this.text,
      _this.deadline,
      _this.state,
    );
  }

  @override
  String toString() {
    final _this = this as Approval;
    return 'Approval(approvalId: ${_this.approvalId}, goalId: ${_this.goalId}, agentId: ${_this.agentId}, mode: ${_this.mode}, risk: ${_this.risk}, reasons: ${_this.reasons}, action: ${_this.action}, text: ${_this.text}, deadline: ${_this.deadline}, state: ${_this.state})';
  }
}

/// @nodoc
abstract mixin class $ApprovalCopyWith<$Res> {
  factory $ApprovalCopyWith(Approval value, $Res Function(Approval) _then) = _$ApprovalCopyWithImpl;
  @useResult
  $Res call({
    String approvalId,
    String goalId,
    String? agentId,
    @JsonKey(unknownEnumValue: ApprovalMode.unknown) ApprovalMode mode,
    @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
    List<String> reasons,
    String action,
    String text,
    @NullableTimestampConverter() DateTime? deadline,
    @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
  });
}

/// @nodoc
class _$ApprovalCopyWithImpl<$Res> implements $ApprovalCopyWith<$Res> {
  _$ApprovalCopyWithImpl(this._self, this._then);

  final Approval _self;
  final $Res Function(Approval) _then;

  /// Create a copy of Approval
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? approvalId = null,
    Object? goalId = null,
    Object? agentId = freezed,
    Object? mode = null,
    Object? risk = null,
    Object? reasons = null,
    Object? action = null,
    Object? text = null,
    Object? deadline = freezed,
    Object? state = null,
  }) {
    return _then(
      Approval(
        approvalId: null == approvalId
            ? _self.approvalId
            : approvalId // ignore: cast_nullable_to_non_nullable
                  as String,
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        mode: null == mode
            ? _self.mode
            : mode // ignore: cast_nullable_to_non_nullable
                  as ApprovalMode,
        risk: null == risk
            ? _self.risk
            : risk // ignore: cast_nullable_to_non_nullable
                  as Risk,
        reasons: null == reasons
            ? _self.reasons
            : reasons // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        deadline: freezed == deadline
            ? _self.deadline
            : deadline // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as ApprovalState,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Approval].
extension ApprovalPatterns on Approval {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Approval value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Approval() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Approval value) $default) {
    final _that = this;
    switch (_that) {
      case _Approval():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Approval value)? $default) {
    final _that = this;
    switch (_that) {
      case _Approval() when $default != null:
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
      String approvalId,
      String goalId,
      String? agentId,
      @JsonKey(unknownEnumValue: ApprovalMode.unknown) ApprovalMode mode,
      @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
      List<String> reasons,
      String action,
      String text,
      @NullableTimestampConverter() DateTime? deadline,
      @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Approval() when $default != null:
        return $default(
          _that.approvalId,
          _that.goalId,
          _that.agentId,
          _that.mode,
          _that.risk,
          _that.reasons,
          _that.action,
          _that.text,
          _that.deadline,
          _that.state,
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
      String approvalId,
      String goalId,
      String? agentId,
      @JsonKey(unknownEnumValue: ApprovalMode.unknown) ApprovalMode mode,
      @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
      List<String> reasons,
      String action,
      String text,
      @NullableTimestampConverter() DateTime? deadline,
      @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Approval():
        return $default(
          _that.approvalId,
          _that.goalId,
          _that.agentId,
          _that.mode,
          _that.risk,
          _that.reasons,
          _that.action,
          _that.text,
          _that.deadline,
          _that.state,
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
      String approvalId,
      String goalId,
      String? agentId,
      @JsonKey(unknownEnumValue: ApprovalMode.unknown) ApprovalMode mode,
      @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
      List<String> reasons,
      String action,
      String text,
      @NullableTimestampConverter() DateTime? deadline,
      @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Approval() when $default != null:
        return $default(
          _that.approvalId,
          _that.goalId,
          _that.agentId,
          _that.mode,
          _that.risk,
          _that.reasons,
          _that.action,
          _that.text,
          _that.deadline,
          _that.state,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Approval implements Approval {
  const _Approval({
    required this.approvalId,
    required this.goalId,
    this.agentId,
    @JsonKey(unknownEnumValue: ApprovalMode.unknown) required this.mode,
    @JsonKey(unknownEnumValue: Risk.unknown) required this.risk,
    List<String> reasons = const <String>[],
    required this.action,
    required this.text,
    @NullableTimestampConverter() this.deadline,
    @JsonKey(unknownEnumValue: ApprovalState.unknown) required this.state,
  }) : _reasons = reasons;
  factory _Approval.fromJson(Map<String, dynamic> json) => _$ApprovalFromJson(json);

  @override
  final String approvalId;
  @override
  final String goalId;
  @override
  final String? agentId;
  @override
  @JsonKey(unknownEnumValue: ApprovalMode.unknown)
  final ApprovalMode mode;
  @override
  @JsonKey(unknownEnumValue: Risk.unknown)
  final Risk risk;
  final List<String> _reasons;
  @override
  @JsonKey()
  List<String> get reasons {
    if (_reasons is EqualUnmodifiableListView) return _reasons;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_reasons);
  }

  /// The kind of action held (`run`, `input`, `close_tab`, …): an open set.
  @override
  final String action;

  /// The whole action, exactly: what Allow lets happen.
  @override
  final String text;
  @override
  @NullableTimestampConverter()
  final DateTime? deadline;
  @override
  @JsonKey(unknownEnumValue: ApprovalState.unknown)
  final ApprovalState state;

  /// Create a copy of Approval
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ApprovalCopyWith<_Approval> get copyWith => __$ApprovalCopyWithImpl<_Approval>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ApprovalToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Approval &&
            (identical(other.approvalId, approvalId) || other.approvalId == approvalId) &&
            (identical(other.goalId, goalId) || other.goalId == goalId) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.mode, mode) || other.mode == mode) &&
            (identical(other.risk, risk) || other.risk == risk) &&
            const DeepCollectionEquality().equals(other.reasons, _reasons) &&
            (identical(other.action, action) || other.action == action) &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.deadline, deadline) || other.deadline == deadline) &&
            (identical(other.state, state) || other.state == state));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      approvalId,
      goalId,
      agentId,
      mode,
      risk,
      const DeepCollectionEquality().hash(_reasons),
      action,
      text,
      deadline,
      state,
    );
  }

  @override
  String toString() {
    return 'Approval(approvalId: $approvalId, goalId: $goalId, agentId: $agentId, mode: $mode, risk: $risk, reasons: $reasons, action: $action, text: $text, deadline: $deadline, state: $state)';
  }
}

/// @nodoc
abstract mixin class _$ApprovalCopyWith<$Res> implements $ApprovalCopyWith<$Res> {
  factory _$ApprovalCopyWith(_Approval value, $Res Function(_Approval) _then) = __$ApprovalCopyWithImpl;
  @override
  @useResult
  $Res call({
    String approvalId,
    String goalId,
    String? agentId,
    @JsonKey(unknownEnumValue: ApprovalMode.unknown) ApprovalMode mode,
    @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
    List<String> reasons,
    String action,
    String text,
    @NullableTimestampConverter() DateTime? deadline,
    @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
  });
}

/// @nodoc
class __$ApprovalCopyWithImpl<$Res> implements _$ApprovalCopyWith<$Res> {
  __$ApprovalCopyWithImpl(this._self, this._then);

  final _Approval _self;
  final $Res Function(_Approval) _then;

  /// Create a copy of Approval
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? approvalId = null,
    Object? goalId = null,
    Object? agentId = freezed,
    Object? mode = null,
    Object? risk = null,
    Object? reasons = null,
    Object? action = null,
    Object? text = null,
    Object? deadline = freezed,
    Object? state = null,
  }) {
    return _then(
      _Approval(
        approvalId: null == approvalId
            ? _self.approvalId
            : approvalId // ignore: cast_nullable_to_non_nullable
                  as String,
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        mode: null == mode
            ? _self.mode
            : mode // ignore: cast_nullable_to_non_nullable
                  as ApprovalMode,
        risk: null == risk
            ? _self.risk
            : risk // ignore: cast_nullable_to_non_nullable
                  as Risk,
        reasons: null == reasons
            ? _self._reasons
            : reasons // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        deadline: freezed == deadline
            ? _self.deadline
            : deadline // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as ApprovalState,
      ),
    );
  }
}

/// @nodoc
mixin _$Question {
  String get questionId;
  String get goalId;
  String get text;
  List<String> get options;
  @NullableTimestampConverter()
  DateTime? get deadline;
  @JsonKey(unknownEnumValue: QuestionState.unknown)
  QuestionState get state;
  String? get answer;

  /// Create a copy of Question
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $QuestionCopyWith<Question> get copyWith => _$QuestionCopyWithImpl<Question>(this as Question, _$identity);

  /// Serializes this Question to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Question;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Question &&
            (identical(other.questionId, _this.questionId) || other.questionId == _this.questionId) &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            const DeepCollectionEquality().equals(other.options, _this.options) &&
            (identical(other.deadline, _this.deadline) || other.deadline == _this.deadline) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.answer, _this.answer) || other.answer == _this.answer));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Question;
    return Object.hash(
      runtimeType,
      _this.questionId,
      _this.goalId,
      _this.text,
      const DeepCollectionEquality().hash(_this.options),
      _this.deadline,
      _this.state,
      _this.answer,
    );
  }

  @override
  String toString() {
    final _this = this as Question;
    return 'Question(questionId: ${_this.questionId}, goalId: ${_this.goalId}, text: ${_this.text}, options: ${_this.options}, deadline: ${_this.deadline}, state: ${_this.state}, answer: ${_this.answer})';
  }
}

/// @nodoc
abstract mixin class $QuestionCopyWith<$Res> {
  factory $QuestionCopyWith(Question value, $Res Function(Question) _then) = _$QuestionCopyWithImpl;
  @useResult
  $Res call({
    String questionId,
    String goalId,
    String text,
    List<String> options,
    @NullableTimestampConverter() DateTime? deadline,
    @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state,
    String? answer,
  });
}

/// @nodoc
class _$QuestionCopyWithImpl<$Res> implements $QuestionCopyWith<$Res> {
  _$QuestionCopyWithImpl(this._self, this._then);

  final Question _self;
  final $Res Function(Question) _then;

  /// Create a copy of Question
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? questionId = null,
    Object? goalId = null,
    Object? text = null,
    Object? options = null,
    Object? deadline = freezed,
    Object? state = null,
    Object? answer = freezed,
  }) {
    return _then(
      Question(
        questionId: null == questionId
            ? _self.questionId
            : questionId // ignore: cast_nullable_to_non_nullable
                  as String,
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        options: null == options
            ? _self.options
            : options // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        deadline: freezed == deadline
            ? _self.deadline
            : deadline // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as QuestionState,
        answer: freezed == answer
            ? _self.answer
            : answer // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Question].
extension QuestionPatterns on Question {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Question value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Question() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Question value) $default) {
    final _that = this;
    switch (_that) {
      case _Question():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Question value)? $default) {
    final _that = this;
    switch (_that) {
      case _Question() when $default != null:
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
      String questionId,
      String goalId,
      String text,
      List<String> options,
      @NullableTimestampConverter() DateTime? deadline,
      @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state,
      String? answer,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Question() when $default != null:
        return $default(
          _that.questionId,
          _that.goalId,
          _that.text,
          _that.options,
          _that.deadline,
          _that.state,
          _that.answer,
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
      String questionId,
      String goalId,
      String text,
      List<String> options,
      @NullableTimestampConverter() DateTime? deadline,
      @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state,
      String? answer,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Question():
        return $default(
          _that.questionId,
          _that.goalId,
          _that.text,
          _that.options,
          _that.deadline,
          _that.state,
          _that.answer,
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
      String questionId,
      String goalId,
      String text,
      List<String> options,
      @NullableTimestampConverter() DateTime? deadline,
      @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state,
      String? answer,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Question() when $default != null:
        return $default(
          _that.questionId,
          _that.goalId,
          _that.text,
          _that.options,
          _that.deadline,
          _that.state,
          _that.answer,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Question implements Question {
  const _Question({
    required this.questionId,
    required this.goalId,
    required this.text,
    List<String> options = const <String>[],
    @NullableTimestampConverter() this.deadline,
    @JsonKey(unknownEnumValue: QuestionState.unknown) required this.state,
    this.answer,
  }) : _options = options;
  factory _Question.fromJson(Map<String, dynamic> json) => _$QuestionFromJson(json);

  @override
  final String questionId;
  @override
  final String goalId;
  @override
  final String text;
  final List<String> _options;
  @override
  @JsonKey()
  List<String> get options {
    if (_options is EqualUnmodifiableListView) return _options;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_options);
  }

  @override
  @NullableTimestampConverter()
  final DateTime? deadline;
  @override
  @JsonKey(unknownEnumValue: QuestionState.unknown)
  final QuestionState state;
  @override
  final String? answer;

  /// Create a copy of Question
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$QuestionCopyWith<_Question> get copyWith => __$QuestionCopyWithImpl<_Question>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$QuestionToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Question &&
            (identical(other.questionId, questionId) || other.questionId == questionId) &&
            (identical(other.goalId, goalId) || other.goalId == goalId) &&
            (identical(other.text, text) || other.text == text) &&
            const DeepCollectionEquality().equals(other.options, _options) &&
            (identical(other.deadline, deadline) || other.deadline == deadline) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.answer, answer) || other.answer == answer));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      questionId,
      goalId,
      text,
      const DeepCollectionEquality().hash(_options),
      deadline,
      state,
      answer,
    );
  }

  @override
  String toString() {
    return 'Question(questionId: $questionId, goalId: $goalId, text: $text, options: $options, deadline: $deadline, state: $state, answer: $answer)';
  }
}

/// @nodoc
abstract mixin class _$QuestionCopyWith<$Res> implements $QuestionCopyWith<$Res> {
  factory _$QuestionCopyWith(_Question value, $Res Function(_Question) _then) = __$QuestionCopyWithImpl;
  @override
  @useResult
  $Res call({
    String questionId,
    String goalId,
    String text,
    List<String> options,
    @NullableTimestampConverter() DateTime? deadline,
    @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state,
    String? answer,
  });
}

/// @nodoc
class __$QuestionCopyWithImpl<$Res> implements _$QuestionCopyWith<$Res> {
  __$QuestionCopyWithImpl(this._self, this._then);

  final _Question _self;
  final $Res Function(_Question) _then;

  /// Create a copy of Question
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? questionId = null,
    Object? goalId = null,
    Object? text = null,
    Object? options = null,
    Object? deadline = freezed,
    Object? state = null,
    Object? answer = freezed,
  }) {
    return _then(
      _Question(
        questionId: null == questionId
            ? _self.questionId
            : questionId // ignore: cast_nullable_to_non_nullable
                  as String,
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        options: null == options
            ? _self._options
            : options // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        deadline: freezed == deadline
            ? _self.deadline
            : deadline // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as QuestionState,
        answer: freezed == answer
            ? _self.answer
            : answer // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$Pending {
  List<Approval> get approvals;
  List<Question> get questions;

  /// Create a copy of Pending
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PendingCopyWith<Pending> get copyWith => _$PendingCopyWithImpl<Pending>(this as Pending, _$identity);

  /// Serializes this Pending to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Pending;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Pending &&
            const DeepCollectionEquality().equals(other.approvals, _this.approvals) &&
            const DeepCollectionEquality().equals(other.questions, _this.questions));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Pending;
    return Object.hash(
      runtimeType,
      const DeepCollectionEquality().hash(_this.approvals),
      const DeepCollectionEquality().hash(_this.questions),
    );
  }

  @override
  String toString() {
    final _this = this as Pending;
    return 'Pending(approvals: ${_this.approvals}, questions: ${_this.questions})';
  }
}

/// @nodoc
abstract mixin class $PendingCopyWith<$Res> {
  factory $PendingCopyWith(Pending value, $Res Function(Pending) _then) = _$PendingCopyWithImpl;
  @useResult
  $Res call({List<Approval> approvals, List<Question> questions});
}

/// @nodoc
class _$PendingCopyWithImpl<$Res> implements $PendingCopyWith<$Res> {
  _$PendingCopyWithImpl(this._self, this._then);

  final Pending _self;
  final $Res Function(Pending) _then;

  /// Create a copy of Pending
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? approvals = null, Object? questions = null}) {
    return _then(
      Pending(
        approvals: null == approvals
            ? _self.approvals
            : approvals // ignore: cast_nullable_to_non_nullable
                  as List<Approval>,
        questions: null == questions
            ? _self.questions
            : questions // ignore: cast_nullable_to_non_nullable
                  as List<Question>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Pending].
extension PendingPatterns on Pending {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Pending value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Pending() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Pending value) $default) {
    final _that = this;
    switch (_that) {
      case _Pending():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Pending value)? $default) {
    final _that = this;
    switch (_that) {
      case _Pending() when $default != null:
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
    TResult Function(List<Approval> approvals, List<Question> questions)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Pending() when $default != null:
        return $default(_that.approvals, _that.questions);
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
  TResult when<TResult extends Object?>(TResult Function(List<Approval> approvals, List<Question> questions) $default) {
    final _that = this;
    switch (_that) {
      case _Pending():
        return $default(_that.approvals, _that.questions);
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
    TResult? Function(List<Approval> approvals, List<Question> questions)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Pending() when $default != null:
        return $default(_that.approvals, _that.questions);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Pending implements Pending {
  const _Pending({List<Approval> approvals = const <Approval>[], List<Question> questions = const <Question>[]})
    : _approvals = approvals,
      _questions = questions;
  factory _Pending.fromJson(Map<String, dynamic> json) => _$PendingFromJson(json);

  final List<Approval> _approvals;
  @override
  @JsonKey()
  List<Approval> get approvals {
    if (_approvals is EqualUnmodifiableListView) return _approvals;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_approvals);
  }

  final List<Question> _questions;
  @override
  @JsonKey()
  List<Question> get questions {
    if (_questions is EqualUnmodifiableListView) return _questions;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_questions);
  }

  /// Create a copy of Pending
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PendingCopyWith<_Pending> get copyWith => __$PendingCopyWithImpl<_Pending>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PendingToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Pending &&
            const DeepCollectionEquality().equals(other.approvals, _approvals) &&
            const DeepCollectionEquality().equals(other.questions, _questions));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      const DeepCollectionEquality().hash(_approvals),
      const DeepCollectionEquality().hash(_questions),
    );
  }

  @override
  String toString() {
    return 'Pending(approvals: $approvals, questions: $questions)';
  }
}

/// @nodoc
abstract mixin class _$PendingCopyWith<$Res> implements $PendingCopyWith<$Res> {
  factory _$PendingCopyWith(_Pending value, $Res Function(_Pending) _then) = __$PendingCopyWithImpl;
  @override
  @useResult
  $Res call({List<Approval> approvals, List<Question> questions});
}

/// @nodoc
class __$PendingCopyWithImpl<$Res> implements _$PendingCopyWith<$Res> {
  __$PendingCopyWithImpl(this._self, this._then);

  final _Pending _self;
  final $Res Function(_Pending) _then;

  /// Create a copy of Pending
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? approvals = null, Object? questions = null}) {
    return _then(
      _Pending(
        approvals: null == approvals
            ? _self._approvals
            : approvals // ignore: cast_nullable_to_non_nullable
                  as List<Approval>,
        questions: null == questions
            ? _self._questions
            : questions // ignore: cast_nullable_to_non_nullable
                  as List<Question>,
      ),
    );
  }
}
