// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'payloads.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AgentStatus {
  String get agentId;
  @JsonKey(unknownEnumValue: AgentState.unknown)
  AgentState get state;
  int? get progress;
  String? get message;
  String? get blockedKind;

  /// While idle: how many things the turn left running (1.7).
  int? get background;
  @NullableTimestampConverter()
  DateTime? get since;

  /// Create a copy of AgentStatus
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentStatusCopyWith<AgentStatus> get copyWith =>
      _$AgentStatusCopyWithImpl<AgentStatus>(this as AgentStatus, _$identity);

  /// Serializes this AgentStatus to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AgentStatus;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentStatus &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.progress, _this.progress) || other.progress == _this.progress) &&
            (identical(other.message, _this.message) || other.message == _this.message) &&
            (identical(other.blockedKind, _this.blockedKind) || other.blockedKind == _this.blockedKind) &&
            (identical(other.background, _this.background) || other.background == _this.background) &&
            (identical(other.since, _this.since) || other.since == _this.since));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AgentStatus;
    return Object.hash(
      runtimeType,
      _this.agentId,
      _this.state,
      _this.progress,
      _this.message,
      _this.blockedKind,
      _this.background,
      _this.since,
    );
  }

  @override
  String toString() {
    final _this = this as AgentStatus;
    return 'AgentStatus(agentId: ${_this.agentId}, state: ${_this.state}, progress: ${_this.progress}, message: ${_this.message}, blockedKind: ${_this.blockedKind}, background: ${_this.background}, since: ${_this.since})';
  }
}

/// @nodoc
abstract mixin class $AgentStatusCopyWith<$Res> {
  factory $AgentStatusCopyWith(AgentStatus value, $Res Function(AgentStatus) _then) = _$AgentStatusCopyWithImpl;
  @useResult
  $Res call({
    String agentId,
    @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
    int? progress,
    String? message,
    String? blockedKind,
    int? background,
    @NullableTimestampConverter() DateTime? since,
  });
}

/// @nodoc
class _$AgentStatusCopyWithImpl<$Res> implements $AgentStatusCopyWith<$Res> {
  _$AgentStatusCopyWithImpl(this._self, this._then);

  final AgentStatus _self;
  final $Res Function(AgentStatus) _then;

  /// Create a copy of AgentStatus
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? agentId = null,
    Object? state = null,
    Object? progress = freezed,
    Object? message = freezed,
    Object? blockedKind = freezed,
    Object? background = freezed,
    Object? since = freezed,
  }) {
    return _then(
      AgentStatus(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as AgentState,
        progress: freezed == progress
            ? _self.progress
            : progress // ignore: cast_nullable_to_non_nullable
                  as int?,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
        blockedKind: freezed == blockedKind
            ? _self.blockedKind
            : blockedKind // ignore: cast_nullable_to_non_nullable
                  as String?,
        background: freezed == background
            ? _self.background
            : background // ignore: cast_nullable_to_non_nullable
                  as int?,
        since: freezed == since
            ? _self.since
            : since // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AgentStatus].
extension AgentStatusPatterns on AgentStatus {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_AgentStatus value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentStatus() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AgentStatus value) $default) {
    final _that = this;
    switch (_that) {
      case _AgentStatus():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AgentStatus value)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentStatus() when $default != null:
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
      String agentId,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int? progress,
      String? message,
      String? blockedKind,
      int? background,
      @NullableTimestampConverter() DateTime? since,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentStatus() when $default != null:
        return $default(
          _that.agentId,
          _that.state,
          _that.progress,
          _that.message,
          _that.blockedKind,
          _that.background,
          _that.since,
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
      String agentId,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int? progress,
      String? message,
      String? blockedKind,
      int? background,
      @NullableTimestampConverter() DateTime? since,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentStatus():
        return $default(
          _that.agentId,
          _that.state,
          _that.progress,
          _that.message,
          _that.blockedKind,
          _that.background,
          _that.since,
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
      String agentId,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int? progress,
      String? message,
      String? blockedKind,
      int? background,
      @NullableTimestampConverter() DateTime? since,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentStatus() when $default != null:
        return $default(
          _that.agentId,
          _that.state,
          _that.progress,
          _that.message,
          _that.blockedKind,
          _that.background,
          _that.since,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AgentStatus implements AgentStatus {
  const _AgentStatus({
    required this.agentId,
    @JsonKey(unknownEnumValue: AgentState.unknown) required this.state,
    this.progress,
    this.message,
    this.blockedKind,
    this.background,
    @NullableTimestampConverter() this.since,
  });
  factory _AgentStatus.fromJson(Map<String, dynamic> json) => _$AgentStatusFromJson(json);

  @override
  final String agentId;
  @override
  @JsonKey(unknownEnumValue: AgentState.unknown)
  final AgentState state;
  @override
  final int? progress;
  @override
  final String? message;
  @override
  final String? blockedKind;

  /// While idle: how many things the turn left running (1.7).
  @override
  final int? background;
  @override
  @NullableTimestampConverter()
  final DateTime? since;

  /// Create a copy of AgentStatus
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentStatusCopyWith<_AgentStatus> get copyWith => __$AgentStatusCopyWithImpl<_AgentStatus>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentStatusToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AgentStatus &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.progress, progress) || other.progress == progress) &&
            (identical(other.message, message) || other.message == message) &&
            (identical(other.blockedKind, blockedKind) || other.blockedKind == blockedKind) &&
            (identical(other.background, background) || other.background == background) &&
            (identical(other.since, since) || other.since == since));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agentId, state, progress, message, blockedKind, background, since);
  }

  @override
  String toString() {
    return 'AgentStatus(agentId: $agentId, state: $state, progress: $progress, message: $message, blockedKind: $blockedKind, background: $background, since: $since)';
  }
}

/// @nodoc
abstract mixin class _$AgentStatusCopyWith<$Res> implements $AgentStatusCopyWith<$Res> {
  factory _$AgentStatusCopyWith(_AgentStatus value, $Res Function(_AgentStatus) _then) = __$AgentStatusCopyWithImpl;
  @override
  @useResult
  $Res call({
    String agentId,
    @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
    int? progress,
    String? message,
    String? blockedKind,
    int? background,
    @NullableTimestampConverter() DateTime? since,
  });
}

/// @nodoc
class __$AgentStatusCopyWithImpl<$Res> implements _$AgentStatusCopyWith<$Res> {
  __$AgentStatusCopyWithImpl(this._self, this._then);

  final _AgentStatus _self;
  final $Res Function(_AgentStatus) _then;

  /// Create a copy of AgentStatus
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? agentId = null,
    Object? state = null,
    Object? progress = freezed,
    Object? message = freezed,
    Object? blockedKind = freezed,
    Object? background = freezed,
    Object? since = freezed,
  }) {
    return _then(
      _AgentStatus(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as AgentState,
        progress: freezed == progress
            ? _self.progress
            : progress // ignore: cast_nullable_to_non_nullable
                  as int?,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
        blockedKind: freezed == blockedKind
            ? _self.blockedKind
            : blockedKind // ignore: cast_nullable_to_non_nullable
                  as String?,
        background: freezed == background
            ? _self.background
            : background // ignore: cast_nullable_to_non_nullable
                  as int?,
        since: freezed == since
            ? _self.since
            : since // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// @nodoc
mixin _$AgentRef {
  String get agentId;

  /// Create a copy of AgentRef
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentRefCopyWith<AgentRef> get copyWith => _$AgentRefCopyWithImpl<AgentRef>(this as AgentRef, _$identity);

  /// Serializes this AgentRef to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AgentRef;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentRef &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AgentRef;
    return Object.hash(runtimeType, _this.agentId);
  }

  @override
  String toString() {
    final _this = this as AgentRef;
    return 'AgentRef(agentId: ${_this.agentId})';
  }
}

/// @nodoc
abstract mixin class $AgentRefCopyWith<$Res> {
  factory $AgentRefCopyWith(AgentRef value, $Res Function(AgentRef) _then) = _$AgentRefCopyWithImpl;
  @useResult
  $Res call({String agentId});
}

/// @nodoc
class _$AgentRefCopyWithImpl<$Res> implements $AgentRefCopyWith<$Res> {
  _$AgentRefCopyWithImpl(this._self, this._then);

  final AgentRef _self;
  final $Res Function(AgentRef) _then;

  /// Create a copy of AgentRef
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? agentId = null}) {
    return _then(
      AgentRef(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AgentRef].
extension AgentRefPatterns on AgentRef {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_AgentRef value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _AgentRef() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AgentRef value) $default) {
    final _that = this;
    switch (_that) {
      case _AgentRef():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AgentRef value)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentRef() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String agentId)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _AgentRef() when $default != null:
        return $default(_that.agentId);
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
  TResult when<TResult extends Object?>(TResult Function(String agentId) $default) {
    final _that = this;
    switch (_that) {
      case _AgentRef():
        return $default(_that.agentId);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String agentId)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentRef() when $default != null:
        return $default(_that.agentId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AgentRef implements AgentRef {
  const _AgentRef({required this.agentId});
  factory _AgentRef.fromJson(Map<String, dynamic> json) => _$AgentRefFromJson(json);

  @override
  final String agentId;

  /// Create a copy of AgentRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentRefCopyWith<_AgentRef> get copyWith => __$AgentRefCopyWithImpl<_AgentRef>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentRefToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AgentRef &&
            (identical(other.agentId, agentId) || other.agentId == agentId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agentId);
  }

  @override
  String toString() {
    return 'AgentRef(agentId: $agentId)';
  }
}

/// @nodoc
abstract mixin class _$AgentRefCopyWith<$Res> implements $AgentRefCopyWith<$Res> {
  factory _$AgentRefCopyWith(_AgentRef value, $Res Function(_AgentRef) _then) = __$AgentRefCopyWithImpl;
  @override
  @useResult
  $Res call({String agentId});
}

/// @nodoc
class __$AgentRefCopyWithImpl<$Res> implements _$AgentRefCopyWith<$Res> {
  __$AgentRefCopyWithImpl(this._self, this._then);

  final _AgentRef _self;
  final $Res Function(_AgentRef) _then;

  /// Create a copy of AgentRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? agentId = null}) {
    return _then(
      _AgentRef(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$FolderRef {
  String get folderId;

  /// Create a copy of FolderRef
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FolderRefCopyWith<FolderRef> get copyWith => _$FolderRefCopyWithImpl<FolderRef>(this as FolderRef, _$identity);

  /// Serializes this FolderRef to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as FolderRef;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is FolderRef &&
            (identical(other.folderId, _this.folderId) || other.folderId == _this.folderId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as FolderRef;
    return Object.hash(runtimeType, _this.folderId);
  }

  @override
  String toString() {
    final _this = this as FolderRef;
    return 'FolderRef(folderId: ${_this.folderId})';
  }
}

/// @nodoc
abstract mixin class $FolderRefCopyWith<$Res> {
  factory $FolderRefCopyWith(FolderRef value, $Res Function(FolderRef) _then) = _$FolderRefCopyWithImpl;
  @useResult
  $Res call({String folderId});
}

/// @nodoc
class _$FolderRefCopyWithImpl<$Res> implements $FolderRefCopyWith<$Res> {
  _$FolderRefCopyWithImpl(this._self, this._then);

  final FolderRef _self;
  final $Res Function(FolderRef) _then;

  /// Create a copy of FolderRef
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? folderId = null}) {
    return _then(
      FolderRef(
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [FolderRef].
extension FolderRefPatterns on FolderRef {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_FolderRef value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _FolderRef() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_FolderRef value) $default) {
    final _that = this;
    switch (_that) {
      case _FolderRef():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_FolderRef value)? $default) {
    final _that = this;
    switch (_that) {
      case _FolderRef() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String folderId)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _FolderRef() when $default != null:
        return $default(_that.folderId);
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
  TResult when<TResult extends Object?>(TResult Function(String folderId) $default) {
    final _that = this;
    switch (_that) {
      case _FolderRef():
        return $default(_that.folderId);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String folderId)? $default) {
    final _that = this;
    switch (_that) {
      case _FolderRef() when $default != null:
        return $default(_that.folderId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _FolderRef implements FolderRef {
  const _FolderRef({required this.folderId});
  factory _FolderRef.fromJson(Map<String, dynamic> json) => _$FolderRefFromJson(json);

  @override
  final String folderId;

  /// Create a copy of FolderRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$FolderRefCopyWith<_FolderRef> get copyWith => __$FolderRefCopyWithImpl<_FolderRef>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$FolderRefToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _FolderRef &&
            (identical(other.folderId, folderId) || other.folderId == folderId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, folderId);
  }

  @override
  String toString() {
    return 'FolderRef(folderId: $folderId)';
  }
}

/// @nodoc
abstract mixin class _$FolderRefCopyWith<$Res> implements $FolderRefCopyWith<$Res> {
  factory _$FolderRefCopyWith(_FolderRef value, $Res Function(_FolderRef) _then) = __$FolderRefCopyWithImpl;
  @override
  @useResult
  $Res call({String folderId});
}

/// @nodoc
class __$FolderRefCopyWithImpl<$Res> implements _$FolderRefCopyWith<$Res> {
  __$FolderRefCopyWithImpl(this._self, this._then);

  final _FolderRef _self;
  final $Res Function(_FolderRef) _then;

  /// Create a copy of FolderRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? folderId = null}) {
    return _then(
      _FolderRef(
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$WorktreeRef {
  String get worktreeId;

  /// Create a copy of WorktreeRef
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorktreeRefCopyWith<WorktreeRef> get copyWith =>
      _$WorktreeRefCopyWithImpl<WorktreeRef>(this as WorktreeRef, _$identity);

  /// Serializes this WorktreeRef to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as WorktreeRef;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorktreeRef &&
            (identical(other.worktreeId, _this.worktreeId) || other.worktreeId == _this.worktreeId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as WorktreeRef;
    return Object.hash(runtimeType, _this.worktreeId);
  }

  @override
  String toString() {
    final _this = this as WorktreeRef;
    return 'WorktreeRef(worktreeId: ${_this.worktreeId})';
  }
}

/// @nodoc
abstract mixin class $WorktreeRefCopyWith<$Res> {
  factory $WorktreeRefCopyWith(WorktreeRef value, $Res Function(WorktreeRef) _then) = _$WorktreeRefCopyWithImpl;
  @useResult
  $Res call({String worktreeId});
}

/// @nodoc
class _$WorktreeRefCopyWithImpl<$Res> implements $WorktreeRefCopyWith<$Res> {
  _$WorktreeRefCopyWithImpl(this._self, this._then);

  final WorktreeRef _self;
  final $Res Function(WorktreeRef) _then;

  /// Create a copy of WorktreeRef
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? worktreeId = null}) {
    return _then(
      WorktreeRef(
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [WorktreeRef].
extension WorktreeRefPatterns on WorktreeRef {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_WorktreeRef value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeRef() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_WorktreeRef value) $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeRef():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_WorktreeRef value)? $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeRef() when $default != null:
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
    TResult Function(String worktreeId)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeRef() when $default != null:
        return $default(_that.worktreeId);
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
  TResult when<TResult extends Object?>(TResult Function(String worktreeId) $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeRef():
        return $default(_that.worktreeId);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String worktreeId)? $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeRef() when $default != null:
        return $default(_that.worktreeId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _WorktreeRef implements WorktreeRef {
  const _WorktreeRef({required this.worktreeId});
  factory _WorktreeRef.fromJson(Map<String, dynamic> json) => _$WorktreeRefFromJson(json);

  @override
  final String worktreeId;

  /// Create a copy of WorktreeRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$WorktreeRefCopyWith<_WorktreeRef> get copyWith => __$WorktreeRefCopyWithImpl<_WorktreeRef>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$WorktreeRefToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _WorktreeRef &&
            (identical(other.worktreeId, worktreeId) || other.worktreeId == worktreeId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, worktreeId);
  }

  @override
  String toString() {
    return 'WorktreeRef(worktreeId: $worktreeId)';
  }
}

/// @nodoc
abstract mixin class _$WorktreeRefCopyWith<$Res> implements $WorktreeRefCopyWith<$Res> {
  factory _$WorktreeRefCopyWith(_WorktreeRef value, $Res Function(_WorktreeRef) _then) = __$WorktreeRefCopyWithImpl;
  @override
  @useResult
  $Res call({String worktreeId});
}

/// @nodoc
class __$WorktreeRefCopyWithImpl<$Res> implements _$WorktreeRefCopyWith<$Res> {
  __$WorktreeRefCopyWithImpl(this._self, this._then);

  final _WorktreeRef _self;
  final $Res Function(_WorktreeRef) _then;

  /// Create a copy of WorktreeRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? worktreeId = null}) {
    return _then(
      _WorktreeRef(
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$ParkedRef {
  String get pinId;

  /// Create a copy of ParkedRef
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ParkedRefCopyWith<ParkedRef> get copyWith => _$ParkedRefCopyWithImpl<ParkedRef>(this as ParkedRef, _$identity);

  /// Serializes this ParkedRef to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ParkedRef;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ParkedRef &&
            (identical(other.pinId, _this.pinId) || other.pinId == _this.pinId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ParkedRef;
    return Object.hash(runtimeType, _this.pinId);
  }

  @override
  String toString() {
    final _this = this as ParkedRef;
    return 'ParkedRef(pinId: ${_this.pinId})';
  }
}

/// @nodoc
abstract mixin class $ParkedRefCopyWith<$Res> {
  factory $ParkedRefCopyWith(ParkedRef value, $Res Function(ParkedRef) _then) = _$ParkedRefCopyWithImpl;
  @useResult
  $Res call({String pinId});
}

/// @nodoc
class _$ParkedRefCopyWithImpl<$Res> implements $ParkedRefCopyWith<$Res> {
  _$ParkedRefCopyWithImpl(this._self, this._then);

  final ParkedRef _self;
  final $Res Function(ParkedRef) _then;

  /// Create a copy of ParkedRef
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? pinId = null}) {
    return _then(
      ParkedRef(
        pinId: null == pinId
            ? _self.pinId
            : pinId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ParkedRef].
extension ParkedRefPatterns on ParkedRef {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_ParkedRef value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _ParkedRef() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ParkedRef value) $default) {
    final _that = this;
    switch (_that) {
      case _ParkedRef():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ParkedRef value)? $default) {
    final _that = this;
    switch (_that) {
      case _ParkedRef() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String pinId)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _ParkedRef() when $default != null:
        return $default(_that.pinId);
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
  TResult when<TResult extends Object?>(TResult Function(String pinId) $default) {
    final _that = this;
    switch (_that) {
      case _ParkedRef():
        return $default(_that.pinId);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String pinId)? $default) {
    final _that = this;
    switch (_that) {
      case _ParkedRef() when $default != null:
        return $default(_that.pinId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ParkedRef implements ParkedRef {
  const _ParkedRef({required this.pinId});
  factory _ParkedRef.fromJson(Map<String, dynamic> json) => _$ParkedRefFromJson(json);

  @override
  final String pinId;

  /// Create a copy of ParkedRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ParkedRefCopyWith<_ParkedRef> get copyWith => __$ParkedRefCopyWithImpl<_ParkedRef>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ParkedRefToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ParkedRef &&
            (identical(other.pinId, pinId) || other.pinId == pinId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, pinId);
  }

  @override
  String toString() {
    return 'ParkedRef(pinId: $pinId)';
  }
}

/// @nodoc
abstract mixin class _$ParkedRefCopyWith<$Res> implements $ParkedRefCopyWith<$Res> {
  factory _$ParkedRefCopyWith(_ParkedRef value, $Res Function(_ParkedRef) _then) = __$ParkedRefCopyWithImpl;
  @override
  @useResult
  $Res call({String pinId});
}

/// @nodoc
class __$ParkedRefCopyWithImpl<$Res> implements _$ParkedRefCopyWith<$Res> {
  __$ParkedRefCopyWithImpl(this._self, this._then);

  final _ParkedRef _self;
  final $Res Function(_ParkedRef) _then;

  /// Create a copy of ParkedRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? pinId = null}) {
    return _then(
      _ParkedRef(
        pinId: null == pinId
            ? _self.pinId
            : pinId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$SysopStatus {
  bool get up;
  @JsonKey(unknownEnumValue: BusState.unknown)
  BusState get bus;
  @JsonKey(unknownEnumValue: SysopState.unknown)
  SysopState get state;
  String get sentence;
  @JsonKey(unknownEnumValue: Autonomy.unknown)
  Autonomy get autonomy;
  int get queueLen;

  /// Create a copy of SysopStatus
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopStatusCopyWith<SysopStatus> get copyWith =>
      _$SysopStatusCopyWithImpl<SysopStatus>(this as SysopStatus, _$identity);

  /// Serializes this SysopStatus to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SysopStatus;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SysopStatus &&
            (identical(other.up, _this.up) || other.up == _this.up) &&
            (identical(other.bus, _this.bus) || other.bus == _this.bus) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.sentence, _this.sentence) || other.sentence == _this.sentence) &&
            (identical(other.autonomy, _this.autonomy) || other.autonomy == _this.autonomy) &&
            (identical(other.queueLen, _this.queueLen) || other.queueLen == _this.queueLen));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SysopStatus;
    return Object.hash(runtimeType, _this.up, _this.bus, _this.state, _this.sentence, _this.autonomy, _this.queueLen);
  }

  @override
  String toString() {
    final _this = this as SysopStatus;
    return 'SysopStatus(up: ${_this.up}, bus: ${_this.bus}, state: ${_this.state}, sentence: ${_this.sentence}, autonomy: ${_this.autonomy}, queueLen: ${_this.queueLen})';
  }
}

/// @nodoc
abstract mixin class $SysopStatusCopyWith<$Res> {
  factory $SysopStatusCopyWith(SysopStatus value, $Res Function(SysopStatus) _then) = _$SysopStatusCopyWithImpl;
  @useResult
  $Res call({
    bool up,
    @JsonKey(unknownEnumValue: BusState.unknown) BusState bus,
    @JsonKey(unknownEnumValue: SysopState.unknown) SysopState state,
    String sentence,
    @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
    int queueLen,
  });
}

/// @nodoc
class _$SysopStatusCopyWithImpl<$Res> implements $SysopStatusCopyWith<$Res> {
  _$SysopStatusCopyWithImpl(this._self, this._then);

  final SysopStatus _self;
  final $Res Function(SysopStatus) _then;

  /// Create a copy of SysopStatus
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
  }) {
    return _then(
      SysopStatus(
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
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SysopStatus].
extension SysopStatusPatterns on SysopStatus {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_SysopStatus value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopStatus() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_SysopStatus value) $default) {
    final _that = this;
    switch (_that) {
      case _SysopStatus():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SysopStatus value)? $default) {
    final _that = this;
    switch (_that) {
      case _SysopStatus() when $default != null:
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
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopStatus() when $default != null:
        return $default(_that.up, _that.bus, _that.state, _that.sentence, _that.autonomy, _that.queueLen);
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
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopStatus():
        return $default(_that.up, _that.bus, _that.state, _that.sentence, _that.autonomy, _that.queueLen);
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
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopStatus() when $default != null:
        return $default(_that.up, _that.bus, _that.state, _that.sentence, _that.autonomy, _that.queueLen);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SysopStatus implements SysopStatus {
  const _SysopStatus({
    required this.up,
    @JsonKey(unknownEnumValue: BusState.unknown) required this.bus,
    @JsonKey(unknownEnumValue: SysopState.unknown) required this.state,
    required this.sentence,
    @JsonKey(unknownEnumValue: Autonomy.unknown) required this.autonomy,
    required this.queueLen,
  });
  factory _SysopStatus.fromJson(Map<String, dynamic> json) => _$SysopStatusFromJson(json);

  @override
  final bool up;
  @override
  @JsonKey(unknownEnumValue: BusState.unknown)
  final BusState bus;
  @override
  @JsonKey(unknownEnumValue: SysopState.unknown)
  final SysopState state;
  @override
  final String sentence;
  @override
  @JsonKey(unknownEnumValue: Autonomy.unknown)
  final Autonomy autonomy;
  @override
  final int queueLen;

  /// Create a copy of SysopStatus
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SysopStatusCopyWith<_SysopStatus> get copyWith => __$SysopStatusCopyWithImpl<_SysopStatus>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SysopStatusToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SysopStatus &&
            (identical(other.up, up) || other.up == up) &&
            (identical(other.bus, bus) || other.bus == bus) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.sentence, sentence) || other.sentence == sentence) &&
            (identical(other.autonomy, autonomy) || other.autonomy == autonomy) &&
            (identical(other.queueLen, queueLen) || other.queueLen == queueLen));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, up, bus, state, sentence, autonomy, queueLen);
  }

  @override
  String toString() {
    return 'SysopStatus(up: $up, bus: $bus, state: $state, sentence: $sentence, autonomy: $autonomy, queueLen: $queueLen)';
  }
}

/// @nodoc
abstract mixin class _$SysopStatusCopyWith<$Res> implements $SysopStatusCopyWith<$Res> {
  factory _$SysopStatusCopyWith(_SysopStatus value, $Res Function(_SysopStatus) _then) = __$SysopStatusCopyWithImpl;
  @override
  @useResult
  $Res call({
    bool up,
    @JsonKey(unknownEnumValue: BusState.unknown) BusState bus,
    @JsonKey(unknownEnumValue: SysopState.unknown) SysopState state,
    String sentence,
    @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
    int queueLen,
  });
}

/// @nodoc
class __$SysopStatusCopyWithImpl<$Res> implements _$SysopStatusCopyWith<$Res> {
  __$SysopStatusCopyWithImpl(this._self, this._then);

  final _SysopStatus _self;
  final $Res Function(_SysopStatus) _then;

  /// Create a copy of SysopStatus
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
  }) {
    return _then(
      _SysopStatus(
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
      ),
    );
  }
}

/// @nodoc
mixin _$GoalRef {
  String get goalId;

  /// Create a copy of GoalRef
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalRefCopyWith<GoalRef> get copyWith => _$GoalRefCopyWithImpl<GoalRef>(this as GoalRef, _$identity);

  /// Serializes this GoalRef to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as GoalRef;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is GoalRef &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as GoalRef;
    return Object.hash(runtimeType, _this.goalId);
  }

  @override
  String toString() {
    final _this = this as GoalRef;
    return 'GoalRef(goalId: ${_this.goalId})';
  }
}

/// @nodoc
abstract mixin class $GoalRefCopyWith<$Res> {
  factory $GoalRefCopyWith(GoalRef value, $Res Function(GoalRef) _then) = _$GoalRefCopyWithImpl;
  @useResult
  $Res call({String goalId});
}

/// @nodoc
class _$GoalRefCopyWithImpl<$Res> implements $GoalRefCopyWith<$Res> {
  _$GoalRefCopyWithImpl(this._self, this._then);

  final GoalRef _self;
  final $Res Function(GoalRef) _then;

  /// Create a copy of GoalRef
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? goalId = null}) {
    return _then(
      GoalRef(
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [GoalRef].
extension GoalRefPatterns on GoalRef {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_GoalRef value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _GoalRef() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_GoalRef value) $default) {
    final _that = this;
    switch (_that) {
      case _GoalRef():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_GoalRef value)? $default) {
    final _that = this;
    switch (_that) {
      case _GoalRef() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String goalId)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _GoalRef() when $default != null:
        return $default(_that.goalId);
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
  TResult when<TResult extends Object?>(TResult Function(String goalId) $default) {
    final _that = this;
    switch (_that) {
      case _GoalRef():
        return $default(_that.goalId);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String goalId)? $default) {
    final _that = this;
    switch (_that) {
      case _GoalRef() when $default != null:
        return $default(_that.goalId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _GoalRef implements GoalRef {
  const _GoalRef({required this.goalId});
  factory _GoalRef.fromJson(Map<String, dynamic> json) => _$GoalRefFromJson(json);

  @override
  final String goalId;

  /// Create a copy of GoalRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$GoalRefCopyWith<_GoalRef> get copyWith => __$GoalRefCopyWithImpl<_GoalRef>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$GoalRefToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _GoalRef &&
            (identical(other.goalId, goalId) || other.goalId == goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, goalId);
  }

  @override
  String toString() {
    return 'GoalRef(goalId: $goalId)';
  }
}

/// @nodoc
abstract mixin class _$GoalRefCopyWith<$Res> implements $GoalRefCopyWith<$Res> {
  factory _$GoalRefCopyWith(_GoalRef value, $Res Function(_GoalRef) _then) = __$GoalRefCopyWithImpl;
  @override
  @useResult
  $Res call({String goalId});
}

/// @nodoc
class __$GoalRefCopyWithImpl<$Res> implements _$GoalRefCopyWith<$Res> {
  __$GoalRefCopyWithImpl(this._self, this._then);

  final _GoalRef _self;
  final $Res Function(_GoalRef) _then;

  /// Create a copy of GoalRef
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? goalId = null}) {
    return _then(
      _GoalRef(
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$GoalSaid {
  String get goalId;
  String get text;

  /// Create a copy of GoalSaid
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalSaidCopyWith<GoalSaid> get copyWith => _$GoalSaidCopyWithImpl<GoalSaid>(this as GoalSaid, _$identity);

  /// Serializes this GoalSaid to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as GoalSaid;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is GoalSaid &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId) &&
            (identical(other.text, _this.text) || other.text == _this.text));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as GoalSaid;
    return Object.hash(runtimeType, _this.goalId, _this.text);
  }

  @override
  String toString() {
    final _this = this as GoalSaid;
    return 'GoalSaid(goalId: ${_this.goalId}, text: ${_this.text})';
  }
}

/// @nodoc
abstract mixin class $GoalSaidCopyWith<$Res> {
  factory $GoalSaidCopyWith(GoalSaid value, $Res Function(GoalSaid) _then) = _$GoalSaidCopyWithImpl;
  @useResult
  $Res call({String goalId, String text});
}

/// @nodoc
class _$GoalSaidCopyWithImpl<$Res> implements $GoalSaidCopyWith<$Res> {
  _$GoalSaidCopyWithImpl(this._self, this._then);

  final GoalSaid _self;
  final $Res Function(GoalSaid) _then;

  /// Create a copy of GoalSaid
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? goalId = null, Object? text = null}) {
    return _then(
      GoalSaid(
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [GoalSaid].
extension GoalSaidPatterns on GoalSaid {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_GoalSaid value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _GoalSaid() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_GoalSaid value) $default) {
    final _that = this;
    switch (_that) {
      case _GoalSaid():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_GoalSaid value)? $default) {
    final _that = this;
    switch (_that) {
      case _GoalSaid() when $default != null:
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
    TResult Function(String goalId, String text)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _GoalSaid() when $default != null:
        return $default(_that.goalId, _that.text);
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
  TResult when<TResult extends Object?>(TResult Function(String goalId, String text) $default) {
    final _that = this;
    switch (_that) {
      case _GoalSaid():
        return $default(_that.goalId, _that.text);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String goalId, String text)? $default) {
    final _that = this;
    switch (_that) {
      case _GoalSaid() when $default != null:
        return $default(_that.goalId, _that.text);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _GoalSaid implements GoalSaid {
  const _GoalSaid({required this.goalId, required this.text});
  factory _GoalSaid.fromJson(Map<String, dynamic> json) => _$GoalSaidFromJson(json);

  @override
  final String goalId;
  @override
  final String text;

  /// Create a copy of GoalSaid
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$GoalSaidCopyWith<_GoalSaid> get copyWith => __$GoalSaidCopyWithImpl<_GoalSaid>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$GoalSaidToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _GoalSaid &&
            (identical(other.goalId, goalId) || other.goalId == goalId) &&
            (identical(other.text, text) || other.text == text));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, goalId, text);
  }

  @override
  String toString() {
    return 'GoalSaid(goalId: $goalId, text: $text)';
  }
}

/// @nodoc
abstract mixin class _$GoalSaidCopyWith<$Res> implements $GoalSaidCopyWith<$Res> {
  factory _$GoalSaidCopyWith(_GoalSaid value, $Res Function(_GoalSaid) _then) = __$GoalSaidCopyWithImpl;
  @override
  @useResult
  $Res call({String goalId, String text});
}

/// @nodoc
class __$GoalSaidCopyWithImpl<$Res> implements _$GoalSaidCopyWith<$Res> {
  __$GoalSaidCopyWithImpl(this._self, this._then);

  final _GoalSaid _self;
  final $Res Function(_GoalSaid) _then;

  /// Create a copy of GoalSaid
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? goalId = null, Object? text = null}) {
    return _then(
      _GoalSaid(
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$GoalEnded {
  String get goalId;
  @JsonKey(unknownEnumValue: GoalState.unknown)
  GoalState get state;
  String? get reply;

  /// 1.15: a timer run that ended with nothing new (Goal.quiet); absent on any other goal.
  @JsonKey(includeIfNull: false)
  bool? get quiet;

  /// 1.16: why it failed (Goal.errorCode); absent unless it failed with a code.
  @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown)
  GoalErrorCode? get errorCode;

  /// 1.17: when the model has quota again (Goal.errorUntil); beside brainQuota only.
  @JsonKey(includeIfNull: false)
  @NullableTimestampConverter()
  DateTime? get errorUntil;

  /// Create a copy of GoalEnded
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalEndedCopyWith<GoalEnded> get copyWith => _$GoalEndedCopyWithImpl<GoalEnded>(this as GoalEnded, _$identity);

  /// Serializes this GoalEnded to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as GoalEnded;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is GoalEnded &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.reply, _this.reply) || other.reply == _this.reply) &&
            (identical(other.quiet, _this.quiet) || other.quiet == _this.quiet) &&
            (identical(other.errorCode, _this.errorCode) || other.errorCode == _this.errorCode) &&
            (identical(other.errorUntil, _this.errorUntil) || other.errorUntil == _this.errorUntil));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as GoalEnded;
    return Object.hash(
      runtimeType,
      _this.goalId,
      _this.state,
      _this.reply,
      _this.quiet,
      _this.errorCode,
      _this.errorUntil,
    );
  }

  @override
  String toString() {
    final _this = this as GoalEnded;
    return 'GoalEnded(goalId: ${_this.goalId}, state: ${_this.state}, reply: ${_this.reply}, quiet: ${_this.quiet}, errorCode: ${_this.errorCode}, errorUntil: ${_this.errorUntil})';
  }
}

/// @nodoc
abstract mixin class $GoalEndedCopyWith<$Res> {
  factory $GoalEndedCopyWith(GoalEnded value, $Res Function(GoalEnded) _then) = _$GoalEndedCopyWithImpl;
  @useResult
  $Res call({
    String goalId,
    @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
    String? reply,
    @JsonKey(includeIfNull: false) bool? quiet,
    @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
    @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
  });
}

/// @nodoc
class _$GoalEndedCopyWithImpl<$Res> implements $GoalEndedCopyWith<$Res> {
  _$GoalEndedCopyWithImpl(this._self, this._then);

  final GoalEnded _self;
  final $Res Function(GoalEnded) _then;

  /// Create a copy of GoalEnded
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? goalId = null,
    Object? state = null,
    Object? reply = freezed,
    Object? quiet = freezed,
    Object? errorCode = freezed,
    Object? errorUntil = freezed,
  }) {
    return _then(
      GoalEnded(
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as GoalState,
        reply: freezed == reply
            ? _self.reply
            : reply // ignore: cast_nullable_to_non_nullable
                  as String?,
        quiet: freezed == quiet
            ? _self.quiet
            : quiet // ignore: cast_nullable_to_non_nullable
                  as bool?,
        errorCode: freezed == errorCode
            ? _self.errorCode
            : errorCode // ignore: cast_nullable_to_non_nullable
                  as GoalErrorCode?,
        errorUntil: freezed == errorUntil
            ? _self.errorUntil
            : errorUntil // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [GoalEnded].
extension GoalEndedPatterns on GoalEnded {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_GoalEnded value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _GoalEnded() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_GoalEnded value) $default) {
    final _that = this;
    switch (_that) {
      case _GoalEnded():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_GoalEnded value)? $default) {
    final _that = this;
    switch (_that) {
      case _GoalEnded() when $default != null:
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
      @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
      String? reply,
      @JsonKey(includeIfNull: false) bool? quiet,
      @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
      @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _GoalEnded() when $default != null:
        return $default(_that.goalId, _that.state, _that.reply, _that.quiet, _that.errorCode, _that.errorUntil);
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
      @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
      String? reply,
      @JsonKey(includeIfNull: false) bool? quiet,
      @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
      @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _GoalEnded():
        return $default(_that.goalId, _that.state, _that.reply, _that.quiet, _that.errorCode, _that.errorUntil);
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
      @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
      String? reply,
      @JsonKey(includeIfNull: false) bool? quiet,
      @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
      @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _GoalEnded() when $default != null:
        return $default(_that.goalId, _that.state, _that.reply, _that.quiet, _that.errorCode, _that.errorUntil);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _GoalEnded implements GoalEnded {
  const _GoalEnded({
    required this.goalId,
    @JsonKey(unknownEnumValue: GoalState.unknown) required this.state,
    this.reply,
    @JsonKey(includeIfNull: false) this.quiet,
    @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) this.errorCode,
    @JsonKey(includeIfNull: false) @NullableTimestampConverter() this.errorUntil,
  });
  factory _GoalEnded.fromJson(Map<String, dynamic> json) => _$GoalEndedFromJson(json);

  @override
  final String goalId;
  @override
  @JsonKey(unknownEnumValue: GoalState.unknown)
  final GoalState state;
  @override
  final String? reply;

  /// 1.15: a timer run that ended with nothing new (Goal.quiet); absent on any other goal.
  @override
  @JsonKey(includeIfNull: false)
  final bool? quiet;

  /// 1.16: why it failed (Goal.errorCode); absent unless it failed with a code.
  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown)
  final GoalErrorCode? errorCode;

  /// 1.17: when the model has quota again (Goal.errorUntil); beside brainQuota only.
  @override
  @JsonKey(includeIfNull: false)
  @NullableTimestampConverter()
  final DateTime? errorUntil;

  /// Create a copy of GoalEnded
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$GoalEndedCopyWith<_GoalEnded> get copyWith => __$GoalEndedCopyWithImpl<_GoalEnded>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$GoalEndedToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _GoalEnded &&
            (identical(other.goalId, goalId) || other.goalId == goalId) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.reply, reply) || other.reply == reply) &&
            (identical(other.quiet, quiet) || other.quiet == quiet) &&
            (identical(other.errorCode, errorCode) || other.errorCode == errorCode) &&
            (identical(other.errorUntil, errorUntil) || other.errorUntil == errorUntil));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, goalId, state, reply, quiet, errorCode, errorUntil);
  }

  @override
  String toString() {
    return 'GoalEnded(goalId: $goalId, state: $state, reply: $reply, quiet: $quiet, errorCode: $errorCode, errorUntil: $errorUntil)';
  }
}

/// @nodoc
abstract mixin class _$GoalEndedCopyWith<$Res> implements $GoalEndedCopyWith<$Res> {
  factory _$GoalEndedCopyWith(_GoalEnded value, $Res Function(_GoalEnded) _then) = __$GoalEndedCopyWithImpl;
  @override
  @useResult
  $Res call({
    String goalId,
    @JsonKey(unknownEnumValue: GoalState.unknown) GoalState state,
    String? reply,
    @JsonKey(includeIfNull: false) bool? quiet,
    @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,
    @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
  });
}

/// @nodoc
class __$GoalEndedCopyWithImpl<$Res> implements _$GoalEndedCopyWith<$Res> {
  __$GoalEndedCopyWithImpl(this._self, this._then);

  final _GoalEnded _self;
  final $Res Function(_GoalEnded) _then;

  /// Create a copy of GoalEnded
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? goalId = null,
    Object? state = null,
    Object? reply = freezed,
    Object? quiet = freezed,
    Object? errorCode = freezed,
    Object? errorUntil = freezed,
  }) {
    return _then(
      _GoalEnded(
        goalId: null == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as GoalState,
        reply: freezed == reply
            ? _self.reply
            : reply // ignore: cast_nullable_to_non_nullable
                  as String?,
        quiet: freezed == quiet
            ? _self.quiet
            : quiet // ignore: cast_nullable_to_non_nullable
                  as bool?,
        errorCode: freezed == errorCode
            ? _self.errorCode
            : errorCode // ignore: cast_nullable_to_non_nullable
                  as GoalErrorCode?,
        errorUntil: freezed == errorUntil
            ? _self.errorUntil
            : errorUntil // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// @nodoc
mixin _$ApprovalResolved {
  String get approvalId;
  @JsonKey(unknownEnumValue: ApprovalState.unknown)
  ApprovalState get state;

  /// A device id, or `panel` for the Studio.
  String? get decidedBy;

  /// Create a copy of ApprovalResolved
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ApprovalResolvedCopyWith<ApprovalResolved> get copyWith =>
      _$ApprovalResolvedCopyWithImpl<ApprovalResolved>(this as ApprovalResolved, _$identity);

  /// Serializes this ApprovalResolved to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ApprovalResolved;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ApprovalResolved &&
            (identical(other.approvalId, _this.approvalId) || other.approvalId == _this.approvalId) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.decidedBy, _this.decidedBy) || other.decidedBy == _this.decidedBy));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ApprovalResolved;
    return Object.hash(runtimeType, _this.approvalId, _this.state, _this.decidedBy);
  }

  @override
  String toString() {
    final _this = this as ApprovalResolved;
    return 'ApprovalResolved(approvalId: ${_this.approvalId}, state: ${_this.state}, decidedBy: ${_this.decidedBy})';
  }
}

/// @nodoc
abstract mixin class $ApprovalResolvedCopyWith<$Res> {
  factory $ApprovalResolvedCopyWith(ApprovalResolved value, $Res Function(ApprovalResolved) _then) =
      _$ApprovalResolvedCopyWithImpl;
  @useResult
  $Res call({
    String approvalId,
    @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
    String? decidedBy,
  });
}

/// @nodoc
class _$ApprovalResolvedCopyWithImpl<$Res> implements $ApprovalResolvedCopyWith<$Res> {
  _$ApprovalResolvedCopyWithImpl(this._self, this._then);

  final ApprovalResolved _self;
  final $Res Function(ApprovalResolved) _then;

  /// Create a copy of ApprovalResolved
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? approvalId = null, Object? state = null, Object? decidedBy = freezed}) {
    return _then(
      ApprovalResolved(
        approvalId: null == approvalId
            ? _self.approvalId
            : approvalId // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as ApprovalState,
        decidedBy: freezed == decidedBy
            ? _self.decidedBy
            : decidedBy // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ApprovalResolved].
extension ApprovalResolvedPatterns on ApprovalResolved {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_ApprovalResolved value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ApprovalResolved() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ApprovalResolved value) $default) {
    final _that = this;
    switch (_that) {
      case _ApprovalResolved():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ApprovalResolved value)? $default) {
    final _that = this;
    switch (_that) {
      case _ApprovalResolved() when $default != null:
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
      @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
      String? decidedBy,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ApprovalResolved() when $default != null:
        return $default(_that.approvalId, _that.state, _that.decidedBy);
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
      @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
      String? decidedBy,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ApprovalResolved():
        return $default(_that.approvalId, _that.state, _that.decidedBy);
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
      @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
      String? decidedBy,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ApprovalResolved() when $default != null:
        return $default(_that.approvalId, _that.state, _that.decidedBy);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ApprovalResolved implements ApprovalResolved {
  const _ApprovalResolved({
    required this.approvalId,
    @JsonKey(unknownEnumValue: ApprovalState.unknown) required this.state,
    this.decidedBy,
  });
  factory _ApprovalResolved.fromJson(Map<String, dynamic> json) => _$ApprovalResolvedFromJson(json);

  @override
  final String approvalId;
  @override
  @JsonKey(unknownEnumValue: ApprovalState.unknown)
  final ApprovalState state;

  /// A device id, or `panel` for the Studio.
  @override
  final String? decidedBy;

  /// Create a copy of ApprovalResolved
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ApprovalResolvedCopyWith<_ApprovalResolved> get copyWith =>
      __$ApprovalResolvedCopyWithImpl<_ApprovalResolved>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ApprovalResolvedToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ApprovalResolved &&
            (identical(other.approvalId, approvalId) || other.approvalId == approvalId) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.decidedBy, decidedBy) || other.decidedBy == decidedBy));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, approvalId, state, decidedBy);
  }

  @override
  String toString() {
    return 'ApprovalResolved(approvalId: $approvalId, state: $state, decidedBy: $decidedBy)';
  }
}

/// @nodoc
abstract mixin class _$ApprovalResolvedCopyWith<$Res> implements $ApprovalResolvedCopyWith<$Res> {
  factory _$ApprovalResolvedCopyWith(_ApprovalResolved value, $Res Function(_ApprovalResolved) _then) =
      __$ApprovalResolvedCopyWithImpl;
  @override
  @useResult
  $Res call({
    String approvalId,
    @JsonKey(unknownEnumValue: ApprovalState.unknown) ApprovalState state,
    String? decidedBy,
  });
}

/// @nodoc
class __$ApprovalResolvedCopyWithImpl<$Res> implements _$ApprovalResolvedCopyWith<$Res> {
  __$ApprovalResolvedCopyWithImpl(this._self, this._then);

  final _ApprovalResolved _self;
  final $Res Function(_ApprovalResolved) _then;

  /// Create a copy of ApprovalResolved
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? approvalId = null, Object? state = null, Object? decidedBy = freezed}) {
    return _then(
      _ApprovalResolved(
        approvalId: null == approvalId
            ? _self.approvalId
            : approvalId // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as ApprovalState,
        decidedBy: freezed == decidedBy
            ? _self.decidedBy
            : decidedBy // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$QuestionResolved {
  String get questionId;
  @JsonKey(unknownEnumValue: QuestionState.unknown)
  QuestionState get state;
  String? get answer;

  /// Create a copy of QuestionResolved
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $QuestionResolvedCopyWith<QuestionResolved> get copyWith =>
      _$QuestionResolvedCopyWithImpl<QuestionResolved>(this as QuestionResolved, _$identity);

  /// Serializes this QuestionResolved to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as QuestionResolved;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is QuestionResolved &&
            (identical(other.questionId, _this.questionId) || other.questionId == _this.questionId) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.answer, _this.answer) || other.answer == _this.answer));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as QuestionResolved;
    return Object.hash(runtimeType, _this.questionId, _this.state, _this.answer);
  }

  @override
  String toString() {
    final _this = this as QuestionResolved;
    return 'QuestionResolved(questionId: ${_this.questionId}, state: ${_this.state}, answer: ${_this.answer})';
  }
}

/// @nodoc
abstract mixin class $QuestionResolvedCopyWith<$Res> {
  factory $QuestionResolvedCopyWith(QuestionResolved value, $Res Function(QuestionResolved) _then) =
      _$QuestionResolvedCopyWithImpl;
  @useResult
  $Res call({String questionId, @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state, String? answer});
}

/// @nodoc
class _$QuestionResolvedCopyWithImpl<$Res> implements $QuestionResolvedCopyWith<$Res> {
  _$QuestionResolvedCopyWithImpl(this._self, this._then);

  final QuestionResolved _self;
  final $Res Function(QuestionResolved) _then;

  /// Create a copy of QuestionResolved
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? questionId = null, Object? state = null, Object? answer = freezed}) {
    return _then(
      QuestionResolved(
        questionId: null == questionId
            ? _self.questionId
            : questionId // ignore: cast_nullable_to_non_nullable
                  as String,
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

/// Adds pattern-matching-related methods to [QuestionResolved].
extension QuestionResolvedPatterns on QuestionResolved {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_QuestionResolved value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _QuestionResolved() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_QuestionResolved value) $default) {
    final _that = this;
    switch (_that) {
      case _QuestionResolved():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_QuestionResolved value)? $default) {
    final _that = this;
    switch (_that) {
      case _QuestionResolved() when $default != null:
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
      @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state,
      String? answer,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _QuestionResolved() when $default != null:
        return $default(_that.questionId, _that.state, _that.answer);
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
      @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state,
      String? answer,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _QuestionResolved():
        return $default(_that.questionId, _that.state, _that.answer);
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
      @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state,
      String? answer,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _QuestionResolved() when $default != null:
        return $default(_that.questionId, _that.state, _that.answer);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _QuestionResolved implements QuestionResolved {
  const _QuestionResolved({
    required this.questionId,
    @JsonKey(unknownEnumValue: QuestionState.unknown) required this.state,
    this.answer,
  });
  factory _QuestionResolved.fromJson(Map<String, dynamic> json) => _$QuestionResolvedFromJson(json);

  @override
  final String questionId;
  @override
  @JsonKey(unknownEnumValue: QuestionState.unknown)
  final QuestionState state;
  @override
  final String? answer;

  /// Create a copy of QuestionResolved
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$QuestionResolvedCopyWith<_QuestionResolved> get copyWith =>
      __$QuestionResolvedCopyWithImpl<_QuestionResolved>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$QuestionResolvedToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _QuestionResolved &&
            (identical(other.questionId, questionId) || other.questionId == questionId) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.answer, answer) || other.answer == answer));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, questionId, state, answer);
  }

  @override
  String toString() {
    return 'QuestionResolved(questionId: $questionId, state: $state, answer: $answer)';
  }
}

/// @nodoc
abstract mixin class _$QuestionResolvedCopyWith<$Res> implements $QuestionResolvedCopyWith<$Res> {
  factory _$QuestionResolvedCopyWith(_QuestionResolved value, $Res Function(_QuestionResolved) _then) =
      __$QuestionResolvedCopyWithImpl;
  @override
  @useResult
  $Res call({String questionId, @JsonKey(unknownEnumValue: QuestionState.unknown) QuestionState state, String? answer});
}

/// @nodoc
class __$QuestionResolvedCopyWithImpl<$Res> implements _$QuestionResolvedCopyWith<$Res> {
  __$QuestionResolvedCopyWithImpl(this._self, this._then);

  final _QuestionResolved _self;
  final $Res Function(_QuestionResolved) _then;

  /// Create a copy of QuestionResolved
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? questionId = null, Object? state = null, Object? answer = freezed}) {
    return _then(
      _QuestionResolved(
        questionId: null == questionId
            ? _self.questionId
            : questionId // ignore: cast_nullable_to_non_nullable
                  as String,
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
mixin _$AgentDialogOpened {
  String get agentId;
  DialogDescriptor get dialog;

  /// Create a copy of AgentDialogOpened
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentDialogOpenedCopyWith<AgentDialogOpened> get copyWith =>
      _$AgentDialogOpenedCopyWithImpl<AgentDialogOpened>(this as AgentDialogOpened, _$identity);

  /// Serializes this AgentDialogOpened to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AgentDialogOpened;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentDialogOpened &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.dialog, _this.dialog) || other.dialog == _this.dialog));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AgentDialogOpened;
    return Object.hash(runtimeType, _this.agentId, _this.dialog);
  }

  @override
  String toString() {
    final _this = this as AgentDialogOpened;
    return 'AgentDialogOpened(agentId: ${_this.agentId}, dialog: ${_this.dialog})';
  }
}

/// @nodoc
abstract mixin class $AgentDialogOpenedCopyWith<$Res> {
  factory $AgentDialogOpenedCopyWith(AgentDialogOpened value, $Res Function(AgentDialogOpened) _then) =
      _$AgentDialogOpenedCopyWithImpl;
  @useResult
  $Res call({String agentId, DialogDescriptor dialog});

  $DialogDescriptorCopyWith<$Res> get dialog;
}

/// @nodoc
class _$AgentDialogOpenedCopyWithImpl<$Res> implements $AgentDialogOpenedCopyWith<$Res> {
  _$AgentDialogOpenedCopyWithImpl(this._self, this._then);

  final AgentDialogOpened _self;
  final $Res Function(AgentDialogOpened) _then;

  /// Create a copy of AgentDialogOpened
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? agentId = null, Object? dialog = null}) {
    return _then(
      AgentDialogOpened(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        dialog: null == dialog
            ? _self.dialog
            : dialog // ignore: cast_nullable_to_non_nullable
                  as DialogDescriptor,
      ),
    );
  }

  /// Create a copy of AgentDialogOpened
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $DialogDescriptorCopyWith<$Res> get dialog {
    return $DialogDescriptorCopyWith<$Res>(_self.dialog, (value) {
      return _then(_self.copyWith(dialog: value));
    });
  }
}

/// Adds pattern-matching-related methods to [AgentDialogOpened].
extension AgentDialogOpenedPatterns on AgentDialogOpened {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_AgentDialogOpened value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentDialogOpened() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AgentDialogOpened value) $default) {
    final _that = this;
    switch (_that) {
      case _AgentDialogOpened():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AgentDialogOpened value)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentDialogOpened() when $default != null:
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
    TResult Function(String agentId, DialogDescriptor dialog)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentDialogOpened() when $default != null:
        return $default(_that.agentId, _that.dialog);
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
  TResult when<TResult extends Object?>(TResult Function(String agentId, DialogDescriptor dialog) $default) {
    final _that = this;
    switch (_that) {
      case _AgentDialogOpened():
        return $default(_that.agentId, _that.dialog);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String agentId, DialogDescriptor dialog)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentDialogOpened() when $default != null:
        return $default(_that.agentId, _that.dialog);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AgentDialogOpened implements AgentDialogOpened {
  const _AgentDialogOpened({required this.agentId, required this.dialog});
  factory _AgentDialogOpened.fromJson(Map<String, dynamic> json) => _$AgentDialogOpenedFromJson(json);

  @override
  final String agentId;
  @override
  final DialogDescriptor dialog;

  /// Create a copy of AgentDialogOpened
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentDialogOpenedCopyWith<_AgentDialogOpened> get copyWith =>
      __$AgentDialogOpenedCopyWithImpl<_AgentDialogOpened>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentDialogOpenedToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AgentDialogOpened &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.dialog, dialog) || other.dialog == dialog));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agentId, dialog);
  }

  @override
  String toString() {
    return 'AgentDialogOpened(agentId: $agentId, dialog: $dialog)';
  }
}

/// @nodoc
abstract mixin class _$AgentDialogOpenedCopyWith<$Res> implements $AgentDialogOpenedCopyWith<$Res> {
  factory _$AgentDialogOpenedCopyWith(_AgentDialogOpened value, $Res Function(_AgentDialogOpened) _then) =
      __$AgentDialogOpenedCopyWithImpl;
  @override
  @useResult
  $Res call({String agentId, DialogDescriptor dialog});

  @override
  $DialogDescriptorCopyWith<$Res> get dialog;
}

/// @nodoc
class __$AgentDialogOpenedCopyWithImpl<$Res> implements _$AgentDialogOpenedCopyWith<$Res> {
  __$AgentDialogOpenedCopyWithImpl(this._self, this._then);

  final _AgentDialogOpened _self;
  final $Res Function(_AgentDialogOpened) _then;

  /// Create a copy of AgentDialogOpened
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? agentId = null, Object? dialog = null}) {
    return _then(
      _AgentDialogOpened(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        dialog: null == dialog
            ? _self.dialog
            : dialog // ignore: cast_nullable_to_non_nullable
                  as DialogDescriptor,
      ),
    );
  }

  /// Create a copy of AgentDialogOpened
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $DialogDescriptorCopyWith<$Res> get dialog {
    return $DialogDescriptorCopyWith<$Res>(_self.dialog, (value) {
      return _then(_self.copyWith(dialog: value));
    });
  }
}

/// @nodoc
mixin _$AgentDialogResolved {
  String get agentId;
  String get dialogId;
  String? get optionId;
  String? get by;

  /// Create a copy of AgentDialogResolved
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentDialogResolvedCopyWith<AgentDialogResolved> get copyWith =>
      _$AgentDialogResolvedCopyWithImpl<AgentDialogResolved>(this as AgentDialogResolved, _$identity);

  /// Serializes this AgentDialogResolved to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AgentDialogResolved;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentDialogResolved &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.dialogId, _this.dialogId) || other.dialogId == _this.dialogId) &&
            (identical(other.optionId, _this.optionId) || other.optionId == _this.optionId) &&
            (identical(other.by, _this.by) || other.by == _this.by));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AgentDialogResolved;
    return Object.hash(runtimeType, _this.agentId, _this.dialogId, _this.optionId, _this.by);
  }

  @override
  String toString() {
    final _this = this as AgentDialogResolved;
    return 'AgentDialogResolved(agentId: ${_this.agentId}, dialogId: ${_this.dialogId}, optionId: ${_this.optionId}, by: ${_this.by})';
  }
}

/// @nodoc
abstract mixin class $AgentDialogResolvedCopyWith<$Res> {
  factory $AgentDialogResolvedCopyWith(AgentDialogResolved value, $Res Function(AgentDialogResolved) _then) =
      _$AgentDialogResolvedCopyWithImpl;
  @useResult
  $Res call({String agentId, String dialogId, String? optionId, String? by});
}

/// @nodoc
class _$AgentDialogResolvedCopyWithImpl<$Res> implements $AgentDialogResolvedCopyWith<$Res> {
  _$AgentDialogResolvedCopyWithImpl(this._self, this._then);

  final AgentDialogResolved _self;
  final $Res Function(AgentDialogResolved) _then;

  /// Create a copy of AgentDialogResolved
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? agentId = null, Object? dialogId = null, Object? optionId = freezed, Object? by = freezed}) {
    return _then(
      AgentDialogResolved(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        dialogId: null == dialogId
            ? _self.dialogId
            : dialogId // ignore: cast_nullable_to_non_nullable
                  as String,
        optionId: freezed == optionId
            ? _self.optionId
            : optionId // ignore: cast_nullable_to_non_nullable
                  as String?,
        by: freezed == by
            ? _self.by
            : by // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AgentDialogResolved].
extension AgentDialogResolvedPatterns on AgentDialogResolved {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_AgentDialogResolved value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentDialogResolved() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AgentDialogResolved value) $default) {
    final _that = this;
    switch (_that) {
      case _AgentDialogResolved():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AgentDialogResolved value)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentDialogResolved() when $default != null:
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
    TResult Function(String agentId, String dialogId, String? optionId, String? by)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentDialogResolved() when $default != null:
        return $default(_that.agentId, _that.dialogId, _that.optionId, _that.by);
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
    TResult Function(String agentId, String dialogId, String? optionId, String? by) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentDialogResolved():
        return $default(_that.agentId, _that.dialogId, _that.optionId, _that.by);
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
    TResult? Function(String agentId, String dialogId, String? optionId, String? by)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentDialogResolved() when $default != null:
        return $default(_that.agentId, _that.dialogId, _that.optionId, _that.by);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AgentDialogResolved implements AgentDialogResolved {
  const _AgentDialogResolved({required this.agentId, required this.dialogId, this.optionId, this.by});
  factory _AgentDialogResolved.fromJson(Map<String, dynamic> json) => _$AgentDialogResolvedFromJson(json);

  @override
  final String agentId;
  @override
  final String dialogId;
  @override
  final String? optionId;
  @override
  final String? by;

  /// Create a copy of AgentDialogResolved
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentDialogResolvedCopyWith<_AgentDialogResolved> get copyWith =>
      __$AgentDialogResolvedCopyWithImpl<_AgentDialogResolved>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentDialogResolvedToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AgentDialogResolved &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.dialogId, dialogId) || other.dialogId == dialogId) &&
            (identical(other.optionId, optionId) || other.optionId == optionId) &&
            (identical(other.by, by) || other.by == by));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agentId, dialogId, optionId, by);
  }

  @override
  String toString() {
    return 'AgentDialogResolved(agentId: $agentId, dialogId: $dialogId, optionId: $optionId, by: $by)';
  }
}

/// @nodoc
abstract mixin class _$AgentDialogResolvedCopyWith<$Res> implements $AgentDialogResolvedCopyWith<$Res> {
  factory _$AgentDialogResolvedCopyWith(_AgentDialogResolved value, $Res Function(_AgentDialogResolved) _then) =
      __$AgentDialogResolvedCopyWithImpl;
  @override
  @useResult
  $Res call({String agentId, String dialogId, String? optionId, String? by});
}

/// @nodoc
class __$AgentDialogResolvedCopyWithImpl<$Res> implements _$AgentDialogResolvedCopyWith<$Res> {
  __$AgentDialogResolvedCopyWithImpl(this._self, this._then);

  final _AgentDialogResolved _self;
  final $Res Function(_AgentDialogResolved) _then;

  /// Create a copy of AgentDialogResolved
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? agentId = null, Object? dialogId = null, Object? optionId = freezed, Object? by = freezed}) {
    return _then(
      _AgentDialogResolved(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        dialogId: null == dialogId
            ? _self.dialogId
            : dialogId // ignore: cast_nullable_to_non_nullable
                  as String,
        optionId: freezed == optionId
            ? _self.optionId
            : optionId // ignore: cast_nullable_to_non_nullable
                  as String?,
        by: freezed == by
            ? _self.by
            : by // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$AgentStalled {
  String get agentId;
  int get silentForS;
  String? get lastActivity;

  /// Create a copy of AgentStalled
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentStalledCopyWith<AgentStalled> get copyWith =>
      _$AgentStalledCopyWithImpl<AgentStalled>(this as AgentStalled, _$identity);

  /// Serializes this AgentStalled to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AgentStalled;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentStalled &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.silentForS, _this.silentForS) || other.silentForS == _this.silentForS) &&
            (identical(other.lastActivity, _this.lastActivity) || other.lastActivity == _this.lastActivity));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AgentStalled;
    return Object.hash(runtimeType, _this.agentId, _this.silentForS, _this.lastActivity);
  }

  @override
  String toString() {
    final _this = this as AgentStalled;
    return 'AgentStalled(agentId: ${_this.agentId}, silentForS: ${_this.silentForS}, lastActivity: ${_this.lastActivity})';
  }
}

/// @nodoc
abstract mixin class $AgentStalledCopyWith<$Res> {
  factory $AgentStalledCopyWith(AgentStalled value, $Res Function(AgentStalled) _then) = _$AgentStalledCopyWithImpl;
  @useResult
  $Res call({String agentId, int silentForS, String? lastActivity});
}

/// @nodoc
class _$AgentStalledCopyWithImpl<$Res> implements $AgentStalledCopyWith<$Res> {
  _$AgentStalledCopyWithImpl(this._self, this._then);

  final AgentStalled _self;
  final $Res Function(AgentStalled) _then;

  /// Create a copy of AgentStalled
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? agentId = null, Object? silentForS = null, Object? lastActivity = freezed}) {
    return _then(
      AgentStalled(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        silentForS: null == silentForS
            ? _self.silentForS
            : silentForS // ignore: cast_nullable_to_non_nullable
                  as int,
        lastActivity: freezed == lastActivity
            ? _self.lastActivity
            : lastActivity // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AgentStalled].
extension AgentStalledPatterns on AgentStalled {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_AgentStalled value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentStalled() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AgentStalled value) $default) {
    final _that = this;
    switch (_that) {
      case _AgentStalled():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AgentStalled value)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentStalled() when $default != null:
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
    TResult Function(String agentId, int silentForS, String? lastActivity)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentStalled() when $default != null:
        return $default(_that.agentId, _that.silentForS, _that.lastActivity);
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
    TResult Function(String agentId, int silentForS, String? lastActivity) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentStalled():
        return $default(_that.agentId, _that.silentForS, _that.lastActivity);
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
    TResult? Function(String agentId, int silentForS, String? lastActivity)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentStalled() when $default != null:
        return $default(_that.agentId, _that.silentForS, _that.lastActivity);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AgentStalled implements AgentStalled {
  const _AgentStalled({required this.agentId, required this.silentForS, this.lastActivity});
  factory _AgentStalled.fromJson(Map<String, dynamic> json) => _$AgentStalledFromJson(json);

  @override
  final String agentId;
  @override
  final int silentForS;
  @override
  final String? lastActivity;

  /// Create a copy of AgentStalled
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentStalledCopyWith<_AgentStalled> get copyWith => __$AgentStalledCopyWithImpl<_AgentStalled>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentStalledToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AgentStalled &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.silentForS, silentForS) || other.silentForS == silentForS) &&
            (identical(other.lastActivity, lastActivity) || other.lastActivity == lastActivity));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agentId, silentForS, lastActivity);
  }

  @override
  String toString() {
    return 'AgentStalled(agentId: $agentId, silentForS: $silentForS, lastActivity: $lastActivity)';
  }
}

/// @nodoc
abstract mixin class _$AgentStalledCopyWith<$Res> implements $AgentStalledCopyWith<$Res> {
  factory _$AgentStalledCopyWith(_AgentStalled value, $Res Function(_AgentStalled) _then) = __$AgentStalledCopyWithImpl;
  @override
  @useResult
  $Res call({String agentId, int silentForS, String? lastActivity});
}

/// @nodoc
class __$AgentStalledCopyWithImpl<$Res> implements _$AgentStalledCopyWith<$Res> {
  __$AgentStalledCopyWithImpl(this._self, this._then);

  final _AgentStalled _self;
  final $Res Function(_AgentStalled) _then;

  /// Create a copy of AgentStalled
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? agentId = null, Object? silentForS = null, Object? lastActivity = freezed}) {
    return _then(
      _AgentStalled(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        silentForS: null == silentForS
            ? _self.silentForS
            : silentForS // ignore: cast_nullable_to_non_nullable
                  as int,
        lastActivity: freezed == lastActivity
            ? _self.lastActivity
            : lastActivity // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$BoxThemeChanged {
  @JsonKey(unknownEnumValue: BoxTheme.unknown)
  BoxTheme get theme;

  /// Create a copy of BoxThemeChanged
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxThemeChangedCopyWith<BoxThemeChanged> get copyWith =>
      _$BoxThemeChangedCopyWithImpl<BoxThemeChanged>(this as BoxThemeChanged, _$identity);

  /// Serializes this BoxThemeChanged to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BoxThemeChanged;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxThemeChanged &&
            (identical(other.theme, _this.theme) || other.theme == _this.theme));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BoxThemeChanged;
    return Object.hash(runtimeType, _this.theme);
  }

  @override
  String toString() {
    final _this = this as BoxThemeChanged;
    return 'BoxThemeChanged(theme: ${_this.theme})';
  }
}

/// @nodoc
abstract mixin class $BoxThemeChangedCopyWith<$Res> {
  factory $BoxThemeChangedCopyWith(BoxThemeChanged value, $Res Function(BoxThemeChanged) _then) =
      _$BoxThemeChangedCopyWithImpl;
  @useResult
  $Res call({@JsonKey(unknownEnumValue: BoxTheme.unknown) BoxTheme theme});
}

/// @nodoc
class _$BoxThemeChangedCopyWithImpl<$Res> implements $BoxThemeChangedCopyWith<$Res> {
  _$BoxThemeChangedCopyWithImpl(this._self, this._then);

  final BoxThemeChanged _self;
  final $Res Function(BoxThemeChanged) _then;

  /// Create a copy of BoxThemeChanged
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? theme = null}) {
    return _then(
      BoxThemeChanged(
        theme: null == theme
            ? _self.theme
            : theme // ignore: cast_nullable_to_non_nullable
                  as BoxTheme,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [BoxThemeChanged].
extension BoxThemeChangedPatterns on BoxThemeChanged {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_BoxThemeChanged value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxThemeChanged() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BoxThemeChanged value) $default) {
    final _that = this;
    switch (_that) {
      case _BoxThemeChanged():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BoxThemeChanged value)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxThemeChanged() when $default != null:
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
    TResult Function(@JsonKey(unknownEnumValue: BoxTheme.unknown) BoxTheme theme)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxThemeChanged() when $default != null:
        return $default(_that.theme);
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
    TResult Function(@JsonKey(unknownEnumValue: BoxTheme.unknown) BoxTheme theme) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxThemeChanged():
        return $default(_that.theme);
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
    TResult? Function(@JsonKey(unknownEnumValue: BoxTheme.unknown) BoxTheme theme)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxThemeChanged() when $default != null:
        return $default(_that.theme);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BoxThemeChanged implements BoxThemeChanged {
  const _BoxThemeChanged({@JsonKey(unknownEnumValue: BoxTheme.unknown) required this.theme});
  factory _BoxThemeChanged.fromJson(Map<String, dynamic> json) => _$BoxThemeChangedFromJson(json);

  @override
  @JsonKey(unknownEnumValue: BoxTheme.unknown)
  final BoxTheme theme;

  /// Create a copy of BoxThemeChanged
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BoxThemeChangedCopyWith<_BoxThemeChanged> get copyWith =>
      __$BoxThemeChangedCopyWithImpl<_BoxThemeChanged>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BoxThemeChangedToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BoxThemeChanged &&
            (identical(other.theme, theme) || other.theme == theme));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, theme);
  }

  @override
  String toString() {
    return 'BoxThemeChanged(theme: $theme)';
  }
}

/// @nodoc
abstract mixin class _$BoxThemeChangedCopyWith<$Res> implements $BoxThemeChangedCopyWith<$Res> {
  factory _$BoxThemeChangedCopyWith(_BoxThemeChanged value, $Res Function(_BoxThemeChanged) _then) =
      __$BoxThemeChangedCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(unknownEnumValue: BoxTheme.unknown) BoxTheme theme});
}

/// @nodoc
class __$BoxThemeChangedCopyWithImpl<$Res> implements _$BoxThemeChangedCopyWith<$Res> {
  __$BoxThemeChangedCopyWithImpl(this._self, this._then);

  final _BoxThemeChanged _self;
  final $Res Function(_BoxThemeChanged) _then;

  /// Create a copy of BoxThemeChanged
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? theme = null}) {
    return _then(
      _BoxThemeChanged(
        theme: null == theme
            ? _self.theme
            : theme // ignore: cast_nullable_to_non_nullable
                  as BoxTheme,
      ),
    );
  }
}

/// @nodoc
mixin _$SysopNotify {
  String get text;
  @JsonKey(unknownEnumValue: NotifyLevel.unknown)
  NotifyLevel get level;
  @JsonKey(unknownEnumValue: AttentionSeverity.unknown)
  AttentionSeverity get severity;

  /// Create a copy of SysopNotify
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopNotifyCopyWith<SysopNotify> get copyWith =>
      _$SysopNotifyCopyWithImpl<SysopNotify>(this as SysopNotify, _$identity);

  /// Serializes this SysopNotify to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SysopNotify;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SysopNotify &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.level, _this.level) || other.level == _this.level) &&
            (identical(other.severity, _this.severity) || other.severity == _this.severity));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SysopNotify;
    return Object.hash(runtimeType, _this.text, _this.level, _this.severity);
  }

  @override
  String toString() {
    final _this = this as SysopNotify;
    return 'SysopNotify(text: ${_this.text}, level: ${_this.level}, severity: ${_this.severity})';
  }
}

/// @nodoc
abstract mixin class $SysopNotifyCopyWith<$Res> {
  factory $SysopNotifyCopyWith(SysopNotify value, $Res Function(SysopNotify) _then) = _$SysopNotifyCopyWithImpl;
  @useResult
  $Res call({
    String text,
    @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel level,
    @JsonKey(unknownEnumValue: AttentionSeverity.unknown) AttentionSeverity severity,
  });
}

/// @nodoc
class _$SysopNotifyCopyWithImpl<$Res> implements $SysopNotifyCopyWith<$Res> {
  _$SysopNotifyCopyWithImpl(this._self, this._then);

  final SysopNotify _self;
  final $Res Function(SysopNotify) _then;

  /// Create a copy of SysopNotify
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? text = null, Object? level = null, Object? severity = null}) {
    return _then(
      SysopNotify(
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        level: null == level
            ? _self.level
            : level // ignore: cast_nullable_to_non_nullable
                  as NotifyLevel,
        severity: null == severity
            ? _self.severity
            : severity // ignore: cast_nullable_to_non_nullable
                  as AttentionSeverity,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SysopNotify].
extension SysopNotifyPatterns on SysopNotify {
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
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_SysopNotify value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopNotify() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_SysopNotify value) $default) {
    final _that = this;
    switch (_that) {
      case _SysopNotify():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SysopNotify value)? $default) {
    final _that = this;
    switch (_that) {
      case _SysopNotify() when $default != null:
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
      String text,
      @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel level,
      @JsonKey(unknownEnumValue: AttentionSeverity.unknown) AttentionSeverity severity,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopNotify() when $default != null:
        return $default(_that.text, _that.level, _that.severity);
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
      String text,
      @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel level,
      @JsonKey(unknownEnumValue: AttentionSeverity.unknown) AttentionSeverity severity,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopNotify():
        return $default(_that.text, _that.level, _that.severity);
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
      String text,
      @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel level,
      @JsonKey(unknownEnumValue: AttentionSeverity.unknown) AttentionSeverity severity,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopNotify() when $default != null:
        return $default(_that.text, _that.level, _that.severity);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SysopNotify implements SysopNotify {
  const _SysopNotify({
    required this.text,
    @JsonKey(unknownEnumValue: NotifyLevel.unknown) required this.level,
    @JsonKey(unknownEnumValue: AttentionSeverity.unknown) required this.severity,
  });
  factory _SysopNotify.fromJson(Map<String, dynamic> json) => _$SysopNotifyFromJson(json);

  @override
  final String text;
  @override
  @JsonKey(unknownEnumValue: NotifyLevel.unknown)
  final NotifyLevel level;
  @override
  @JsonKey(unknownEnumValue: AttentionSeverity.unknown)
  final AttentionSeverity severity;

  /// Create a copy of SysopNotify
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SysopNotifyCopyWith<_SysopNotify> get copyWith => __$SysopNotifyCopyWithImpl<_SysopNotify>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SysopNotifyToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SysopNotify &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.level, level) || other.level == level) &&
            (identical(other.severity, severity) || other.severity == severity));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, text, level, severity);
  }

  @override
  String toString() {
    return 'SysopNotify(text: $text, level: $level, severity: $severity)';
  }
}

/// @nodoc
abstract mixin class _$SysopNotifyCopyWith<$Res> implements $SysopNotifyCopyWith<$Res> {
  factory _$SysopNotifyCopyWith(_SysopNotify value, $Res Function(_SysopNotify) _then) = __$SysopNotifyCopyWithImpl;
  @override
  @useResult
  $Res call({
    String text,
    @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel level,
    @JsonKey(unknownEnumValue: AttentionSeverity.unknown) AttentionSeverity severity,
  });
}

/// @nodoc
class __$SysopNotifyCopyWithImpl<$Res> implements _$SysopNotifyCopyWith<$Res> {
  __$SysopNotifyCopyWithImpl(this._self, this._then);

  final _SysopNotify _self;
  final $Res Function(_SysopNotify) _then;

  /// Create a copy of SysopNotify
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? text = null, Object? level = null, Object? severity = null}) {
    return _then(
      _SysopNotify(
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        level: null == level
            ? _self.level
            : level // ignore: cast_nullable_to_non_nullable
                  as NotifyLevel,
        severity: null == severity
            ? _self.severity
            : severity // ignore: cast_nullable_to_non_nullable
                  as AttentionSeverity,
      ),
    );
  }
}
