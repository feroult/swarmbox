// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'parked.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Parked {
  String get pinId;
  String get title;
  @JsonKey(unknownEnumValue: AgentKind.unknown)
  AgentKind get kind;
  String get cwd;
  String? get folderId;
  @JsonKey(unknownEnumValue: ResumeMode.unknown)
  ResumeMode get resume;

  /// Its folder no longer exists.
  bool get missingCwd;
  AgentWorktree? get worktree;

  /// Create a copy of Parked
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ParkedCopyWith<Parked> get copyWith => _$ParkedCopyWithImpl<Parked>(this as Parked, _$identity);

  /// Serializes this Parked to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Parked;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Parked &&
            (identical(other.pinId, _this.pinId) || other.pinId == _this.pinId) &&
            (identical(other.title, _this.title) || other.title == _this.title) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.cwd, _this.cwd) || other.cwd == _this.cwd) &&
            (identical(other.folderId, _this.folderId) || other.folderId == _this.folderId) &&
            (identical(other.resume, _this.resume) || other.resume == _this.resume) &&
            (identical(other.missingCwd, _this.missingCwd) || other.missingCwd == _this.missingCwd) &&
            (identical(other.worktree, _this.worktree) || other.worktree == _this.worktree));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Parked;
    return Object.hash(
      runtimeType,
      _this.pinId,
      _this.title,
      _this.kind,
      _this.cwd,
      _this.folderId,
      _this.resume,
      _this.missingCwd,
      _this.worktree,
    );
  }

  @override
  String toString() {
    final _this = this as Parked;
    return 'Parked(pinId: ${_this.pinId}, title: ${_this.title}, kind: ${_this.kind}, cwd: ${_this.cwd}, folderId: ${_this.folderId}, resume: ${_this.resume}, missingCwd: ${_this.missingCwd}, worktree: ${_this.worktree})';
  }
}

/// @nodoc
abstract mixin class $ParkedCopyWith<$Res> {
  factory $ParkedCopyWith(Parked value, $Res Function(Parked) _then) = _$ParkedCopyWithImpl;
  @useResult
  $Res call({
    String pinId,
    String title,
    @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
    String cwd,
    String? folderId,
    @JsonKey(unknownEnumValue: ResumeMode.unknown) ResumeMode resume,
    bool missingCwd,
    AgentWorktree? worktree,
  });

  $AgentWorktreeCopyWith<$Res>? get worktree;
}

/// @nodoc
class _$ParkedCopyWithImpl<$Res> implements $ParkedCopyWith<$Res> {
  _$ParkedCopyWithImpl(this._self, this._then);

  final Parked _self;
  final $Res Function(Parked) _then;

  /// Create a copy of Parked
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? pinId = null,
    Object? title = null,
    Object? kind = null,
    Object? cwd = null,
    Object? folderId = freezed,
    Object? resume = null,
    Object? missingCwd = null,
    Object? worktree = freezed,
  }) {
    return _then(
      Parked(
        pinId: null == pinId
            ? _self.pinId
            : pinId // ignore: cast_nullable_to_non_nullable
                  as String,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as AgentKind,
        cwd: null == cwd
            ? _self.cwd
            : cwd // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: freezed == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String?,
        resume: null == resume
            ? _self.resume
            : resume // ignore: cast_nullable_to_non_nullable
                  as ResumeMode,
        missingCwd: null == missingCwd
            ? _self.missingCwd
            : missingCwd // ignore: cast_nullable_to_non_nullable
                  as bool,
        worktree: freezed == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as AgentWorktree?,
      ),
    );
  }

  /// Create a copy of Parked
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentWorktreeCopyWith<$Res>? get worktree {
    if (_self.worktree == null) {
      return null;
    }

    return $AgentWorktreeCopyWith<$Res>(_self.worktree!, (value) {
      return _then(_self.copyWith(worktree: value));
    });
  }
}

/// Adds pattern-matching-related methods to [Parked].
extension ParkedPatterns on Parked {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Parked value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Parked() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Parked value) $default) {
    final _that = this;
    switch (_that) {
      case _Parked():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Parked value)? $default) {
    final _that = this;
    switch (_that) {
      case _Parked() when $default != null:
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
      String pinId,
      String title,
      @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
      String cwd,
      String? folderId,
      @JsonKey(unknownEnumValue: ResumeMode.unknown) ResumeMode resume,
      bool missingCwd,
      AgentWorktree? worktree,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Parked() when $default != null:
        return $default(
          _that.pinId,
          _that.title,
          _that.kind,
          _that.cwd,
          _that.folderId,
          _that.resume,
          _that.missingCwd,
          _that.worktree,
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
      String pinId,
      String title,
      @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
      String cwd,
      String? folderId,
      @JsonKey(unknownEnumValue: ResumeMode.unknown) ResumeMode resume,
      bool missingCwd,
      AgentWorktree? worktree,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Parked():
        return $default(
          _that.pinId,
          _that.title,
          _that.kind,
          _that.cwd,
          _that.folderId,
          _that.resume,
          _that.missingCwd,
          _that.worktree,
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
      String pinId,
      String title,
      @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
      String cwd,
      String? folderId,
      @JsonKey(unknownEnumValue: ResumeMode.unknown) ResumeMode resume,
      bool missingCwd,
      AgentWorktree? worktree,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Parked() when $default != null:
        return $default(
          _that.pinId,
          _that.title,
          _that.kind,
          _that.cwd,
          _that.folderId,
          _that.resume,
          _that.missingCwd,
          _that.worktree,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Parked implements Parked {
  const _Parked({
    required this.pinId,
    required this.title,
    @JsonKey(unknownEnumValue: AgentKind.unknown) required this.kind,
    required this.cwd,
    this.folderId,
    @JsonKey(unknownEnumValue: ResumeMode.unknown) required this.resume,
    required this.missingCwd,
    this.worktree,
  });
  factory _Parked.fromJson(Map<String, dynamic> json) => _$ParkedFromJson(json);

  @override
  final String pinId;
  @override
  final String title;
  @override
  @JsonKey(unknownEnumValue: AgentKind.unknown)
  final AgentKind kind;
  @override
  final String cwd;
  @override
  final String? folderId;
  @override
  @JsonKey(unknownEnumValue: ResumeMode.unknown)
  final ResumeMode resume;

  /// Its folder no longer exists.
  @override
  final bool missingCwd;
  @override
  final AgentWorktree? worktree;

  /// Create a copy of Parked
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ParkedCopyWith<_Parked> get copyWith => __$ParkedCopyWithImpl<_Parked>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ParkedToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Parked &&
            (identical(other.pinId, pinId) || other.pinId == pinId) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.cwd, cwd) || other.cwd == cwd) &&
            (identical(other.folderId, folderId) || other.folderId == folderId) &&
            (identical(other.resume, resume) || other.resume == resume) &&
            (identical(other.missingCwd, missingCwd) || other.missingCwd == missingCwd) &&
            (identical(other.worktree, worktree) || other.worktree == worktree));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, pinId, title, kind, cwd, folderId, resume, missingCwd, worktree);
  }

  @override
  String toString() {
    return 'Parked(pinId: $pinId, title: $title, kind: $kind, cwd: $cwd, folderId: $folderId, resume: $resume, missingCwd: $missingCwd, worktree: $worktree)';
  }
}

/// @nodoc
abstract mixin class _$ParkedCopyWith<$Res> implements $ParkedCopyWith<$Res> {
  factory _$ParkedCopyWith(_Parked value, $Res Function(_Parked) _then) = __$ParkedCopyWithImpl;
  @override
  @useResult
  $Res call({
    String pinId,
    String title,
    @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
    String cwd,
    String? folderId,
    @JsonKey(unknownEnumValue: ResumeMode.unknown) ResumeMode resume,
    bool missingCwd,
    AgentWorktree? worktree,
  });

  @override
  $AgentWorktreeCopyWith<$Res>? get worktree;
}

/// @nodoc
class __$ParkedCopyWithImpl<$Res> implements _$ParkedCopyWith<$Res> {
  __$ParkedCopyWithImpl(this._self, this._then);

  final _Parked _self;
  final $Res Function(_Parked) _then;

  /// Create a copy of Parked
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? pinId = null,
    Object? title = null,
    Object? kind = null,
    Object? cwd = null,
    Object? folderId = freezed,
    Object? resume = null,
    Object? missingCwd = null,
    Object? worktree = freezed,
  }) {
    return _then(
      _Parked(
        pinId: null == pinId
            ? _self.pinId
            : pinId // ignore: cast_nullable_to_non_nullable
                  as String,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as AgentKind,
        cwd: null == cwd
            ? _self.cwd
            : cwd // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: freezed == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String?,
        resume: null == resume
            ? _self.resume
            : resume // ignore: cast_nullable_to_non_nullable
                  as ResumeMode,
        missingCwd: null == missingCwd
            ? _self.missingCwd
            : missingCwd // ignore: cast_nullable_to_non_nullable
                  as bool,
        worktree: freezed == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as AgentWorktree?,
      ),
    );
  }

  /// Create a copy of Parked
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentWorktreeCopyWith<$Res>? get worktree {
    if (_self.worktree == null) {
      return null;
    }

    return $AgentWorktreeCopyWith<$Res>(_self.worktree!, (value) {
      return _then(_self.copyWith(worktree: value));
    });
  }
}
