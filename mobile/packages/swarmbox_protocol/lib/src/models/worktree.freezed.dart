// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'worktree.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Worktree {
  String get worktreeId;
  String get folderId;
  String get branch;

  /// The branch it merges into.
  String get base;

  /// Its commits not on [base].
  int get ahead;
  int get uncommitted;

  /// A dry-run merge into [base] succeeds.
  bool get canMerge;

  /// Files that would conflict.
  int get conflicts;
  @TimestampConverter()
  DateTime get createdAt;

  /// Create a copy of Worktree
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorktreeCopyWith<Worktree> get copyWith => _$WorktreeCopyWithImpl<Worktree>(this as Worktree, _$identity);

  /// Serializes this Worktree to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Worktree;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Worktree &&
            (identical(other.worktreeId, _this.worktreeId) || other.worktreeId == _this.worktreeId) &&
            (identical(other.folderId, _this.folderId) || other.folderId == _this.folderId) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.base, _this.base) || other.base == _this.base) &&
            (identical(other.ahead, _this.ahead) || other.ahead == _this.ahead) &&
            (identical(other.uncommitted, _this.uncommitted) || other.uncommitted == _this.uncommitted) &&
            (identical(other.canMerge, _this.canMerge) || other.canMerge == _this.canMerge) &&
            (identical(other.conflicts, _this.conflicts) || other.conflicts == _this.conflicts) &&
            (identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Worktree;
    return Object.hash(
      runtimeType,
      _this.worktreeId,
      _this.folderId,
      _this.branch,
      _this.base,
      _this.ahead,
      _this.uncommitted,
      _this.canMerge,
      _this.conflicts,
      _this.createdAt,
    );
  }

  @override
  String toString() {
    final _this = this as Worktree;
    return 'Worktree(worktreeId: ${_this.worktreeId}, folderId: ${_this.folderId}, branch: ${_this.branch}, base: ${_this.base}, ahead: ${_this.ahead}, uncommitted: ${_this.uncommitted}, canMerge: ${_this.canMerge}, conflicts: ${_this.conflicts}, createdAt: ${_this.createdAt})';
  }
}

/// @nodoc
abstract mixin class $WorktreeCopyWith<$Res> {
  factory $WorktreeCopyWith(Worktree value, $Res Function(Worktree) _then) = _$WorktreeCopyWithImpl;
  @useResult
  $Res call({
    String worktreeId,
    String folderId,
    String branch,
    String base,
    int ahead,
    int uncommitted,
    bool canMerge,
    int conflicts,
    @TimestampConverter() DateTime createdAt,
  });
}

/// @nodoc
class _$WorktreeCopyWithImpl<$Res> implements $WorktreeCopyWith<$Res> {
  _$WorktreeCopyWithImpl(this._self, this._then);

  final Worktree _self;
  final $Res Function(Worktree) _then;

  /// Create a copy of Worktree
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? worktreeId = null,
    Object? folderId = null,
    Object? branch = null,
    Object? base = null,
    Object? ahead = null,
    Object? uncommitted = null,
    Object? canMerge = null,
    Object? conflicts = null,
    Object? createdAt = null,
  }) {
    return _then(
      Worktree(
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        uncommitted: null == uncommitted
            ? _self.uncommitted
            : uncommitted // ignore: cast_nullable_to_non_nullable
                  as int,
        canMerge: null == canMerge
            ? _self.canMerge
            : canMerge // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflicts: null == conflicts
            ? _self.conflicts
            : conflicts // ignore: cast_nullable_to_non_nullable
                  as int,
        createdAt: null == createdAt
            ? _self.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Worktree].
extension WorktreePatterns on Worktree {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Worktree value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Worktree() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Worktree value) $default) {
    final _that = this;
    switch (_that) {
      case _Worktree():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Worktree value)? $default) {
    final _that = this;
    switch (_that) {
      case _Worktree() when $default != null:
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
      String worktreeId,
      String folderId,
      String branch,
      String base,
      int ahead,
      int uncommitted,
      bool canMerge,
      int conflicts,
      @TimestampConverter() DateTime createdAt,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Worktree() when $default != null:
        return $default(
          _that.worktreeId,
          _that.folderId,
          _that.branch,
          _that.base,
          _that.ahead,
          _that.uncommitted,
          _that.canMerge,
          _that.conflicts,
          _that.createdAt,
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
      String worktreeId,
      String folderId,
      String branch,
      String base,
      int ahead,
      int uncommitted,
      bool canMerge,
      int conflicts,
      @TimestampConverter() DateTime createdAt,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Worktree():
        return $default(
          _that.worktreeId,
          _that.folderId,
          _that.branch,
          _that.base,
          _that.ahead,
          _that.uncommitted,
          _that.canMerge,
          _that.conflicts,
          _that.createdAt,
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
      String worktreeId,
      String folderId,
      String branch,
      String base,
      int ahead,
      int uncommitted,
      bool canMerge,
      int conflicts,
      @TimestampConverter() DateTime createdAt,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Worktree() when $default != null:
        return $default(
          _that.worktreeId,
          _that.folderId,
          _that.branch,
          _that.base,
          _that.ahead,
          _that.uncommitted,
          _that.canMerge,
          _that.conflicts,
          _that.createdAt,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Worktree implements Worktree {
  const _Worktree({
    required this.worktreeId,
    required this.folderId,
    required this.branch,
    required this.base,
    required this.ahead,
    required this.uncommitted,
    required this.canMerge,
    required this.conflicts,
    @TimestampConverter() required this.createdAt,
  });
  factory _Worktree.fromJson(Map<String, dynamic> json) => _$WorktreeFromJson(json);

  @override
  final String worktreeId;
  @override
  final String folderId;
  @override
  final String branch;

  /// The branch it merges into.
  @override
  final String base;

  /// Its commits not on [base].
  @override
  final int ahead;
  @override
  final int uncommitted;

  /// A dry-run merge into [base] succeeds.
  @override
  final bool canMerge;

  /// Files that would conflict.
  @override
  final int conflicts;
  @override
  @TimestampConverter()
  final DateTime createdAt;

  /// Create a copy of Worktree
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$WorktreeCopyWith<_Worktree> get copyWith => __$WorktreeCopyWithImpl<_Worktree>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$WorktreeToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Worktree &&
            (identical(other.worktreeId, worktreeId) || other.worktreeId == worktreeId) &&
            (identical(other.folderId, folderId) || other.folderId == folderId) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.base, base) || other.base == base) &&
            (identical(other.ahead, ahead) || other.ahead == ahead) &&
            (identical(other.uncommitted, uncommitted) || other.uncommitted == uncommitted) &&
            (identical(other.canMerge, canMerge) || other.canMerge == canMerge) &&
            (identical(other.conflicts, conflicts) || other.conflicts == conflicts) &&
            (identical(other.createdAt, createdAt) || other.createdAt == createdAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      worktreeId,
      folderId,
      branch,
      base,
      ahead,
      uncommitted,
      canMerge,
      conflicts,
      createdAt,
    );
  }

  @override
  String toString() {
    return 'Worktree(worktreeId: $worktreeId, folderId: $folderId, branch: $branch, base: $base, ahead: $ahead, uncommitted: $uncommitted, canMerge: $canMerge, conflicts: $conflicts, createdAt: $createdAt)';
  }
}

/// @nodoc
abstract mixin class _$WorktreeCopyWith<$Res> implements $WorktreeCopyWith<$Res> {
  factory _$WorktreeCopyWith(_Worktree value, $Res Function(_Worktree) _then) = __$WorktreeCopyWithImpl;
  @override
  @useResult
  $Res call({
    String worktreeId,
    String folderId,
    String branch,
    String base,
    int ahead,
    int uncommitted,
    bool canMerge,
    int conflicts,
    @TimestampConverter() DateTime createdAt,
  });
}

/// @nodoc
class __$WorktreeCopyWithImpl<$Res> implements _$WorktreeCopyWith<$Res> {
  __$WorktreeCopyWithImpl(this._self, this._then);

  final _Worktree _self;
  final $Res Function(_Worktree) _then;

  /// Create a copy of Worktree
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? worktreeId = null,
    Object? folderId = null,
    Object? branch = null,
    Object? base = null,
    Object? ahead = null,
    Object? uncommitted = null,
    Object? canMerge = null,
    Object? conflicts = null,
    Object? createdAt = null,
  }) {
    return _then(
      _Worktree(
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        uncommitted: null == uncommitted
            ? _self.uncommitted
            : uncommitted // ignore: cast_nullable_to_non_nullable
                  as int,
        canMerge: null == canMerge
            ? _self.canMerge
            : canMerge // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflicts: null == conflicts
            ? _self.conflicts
            : conflicts // ignore: cast_nullable_to_non_nullable
                  as int,
        createdAt: null == createdAt
            ? _self.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}
