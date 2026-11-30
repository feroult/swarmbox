// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'folder.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Folder {
  String get folderId;
  String get name;

  /// With the box user's home as `~`.
  String get path;
  bool get git;
  String? get branch;

  /// Changes not committed in the main checkout.
  int? get uncommitted;

  /// Commits of the main branch not on its upstream: commits to push.
  int? get ahead;
  int? get behind;
  String? get upstream;
  RepoContext? get context;

  /// Create a copy of Folder
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FolderCopyWith<Folder> get copyWith => _$FolderCopyWithImpl<Folder>(this as Folder, _$identity);

  /// Serializes this Folder to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Folder;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Folder &&
            (identical(other.folderId, _this.folderId) || other.folderId == _this.folderId) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.git, _this.git) || other.git == _this.git) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.uncommitted, _this.uncommitted) || other.uncommitted == _this.uncommitted) &&
            (identical(other.ahead, _this.ahead) || other.ahead == _this.ahead) &&
            (identical(other.behind, _this.behind) || other.behind == _this.behind) &&
            (identical(other.upstream, _this.upstream) || other.upstream == _this.upstream) &&
            (identical(other.context, _this.context) || other.context == _this.context));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Folder;
    return Object.hash(
      runtimeType,
      _this.folderId,
      _this.name,
      _this.path,
      _this.git,
      _this.branch,
      _this.uncommitted,
      _this.ahead,
      _this.behind,
      _this.upstream,
      _this.context,
    );
  }

  @override
  String toString() {
    final _this = this as Folder;
    return 'Folder(folderId: ${_this.folderId}, name: ${_this.name}, path: ${_this.path}, git: ${_this.git}, branch: ${_this.branch}, uncommitted: ${_this.uncommitted}, ahead: ${_this.ahead}, behind: ${_this.behind}, upstream: ${_this.upstream}, context: ${_this.context})';
  }
}

/// @nodoc
abstract mixin class $FolderCopyWith<$Res> {
  factory $FolderCopyWith(Folder value, $Res Function(Folder) _then) = _$FolderCopyWithImpl;
  @useResult
  $Res call({
    String folderId,
    String name,
    String path,
    bool git,
    String? branch,
    int? uncommitted,
    int? ahead,
    int? behind,
    String? upstream,
    RepoContext? context,
  });

  $RepoContextCopyWith<$Res>? get context;
}

/// @nodoc
class _$FolderCopyWithImpl<$Res> implements $FolderCopyWith<$Res> {
  _$FolderCopyWithImpl(this._self, this._then);

  final Folder _self;
  final $Res Function(Folder) _then;

  /// Create a copy of Folder
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? folderId = null,
    Object? name = null,
    Object? path = null,
    Object? git = null,
    Object? branch = freezed,
    Object? uncommitted = freezed,
    Object? ahead = freezed,
    Object? behind = freezed,
    Object? upstream = freezed,
    Object? context = freezed,
  }) {
    return _then(
      Folder(
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        git: null == git
            ? _self.git
            : git // ignore: cast_nullable_to_non_nullable
                  as bool,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        uncommitted: freezed == uncommitted
            ? _self.uncommitted
            : uncommitted // ignore: cast_nullable_to_non_nullable
                  as int?,
        ahead: freezed == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int?,
        behind: freezed == behind
            ? _self.behind
            : behind // ignore: cast_nullable_to_non_nullable
                  as int?,
        upstream: freezed == upstream
            ? _self.upstream
            : upstream // ignore: cast_nullable_to_non_nullable
                  as String?,
        context: freezed == context
            ? _self.context
            : context // ignore: cast_nullable_to_non_nullable
                  as RepoContext?,
      ),
    );
  }

  /// Create a copy of Folder
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $RepoContextCopyWith<$Res>? get context {
    if (_self.context == null) {
      return null;
    }

    return $RepoContextCopyWith<$Res>(_self.context!, (value) {
      return _then(_self.copyWith(context: value));
    });
  }
}

/// Adds pattern-matching-related methods to [Folder].
extension FolderPatterns on Folder {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Folder value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Folder() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Folder value) $default) {
    final _that = this;
    switch (_that) {
      case _Folder():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Folder value)? $default) {
    final _that = this;
    switch (_that) {
      case _Folder() when $default != null:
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
      String folderId,
      String name,
      String path,
      bool git,
      String? branch,
      int? uncommitted,
      int? ahead,
      int? behind,
      String? upstream,
      RepoContext? context,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Folder() when $default != null:
        return $default(
          _that.folderId,
          _that.name,
          _that.path,
          _that.git,
          _that.branch,
          _that.uncommitted,
          _that.ahead,
          _that.behind,
          _that.upstream,
          _that.context,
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
      String folderId,
      String name,
      String path,
      bool git,
      String? branch,
      int? uncommitted,
      int? ahead,
      int? behind,
      String? upstream,
      RepoContext? context,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Folder():
        return $default(
          _that.folderId,
          _that.name,
          _that.path,
          _that.git,
          _that.branch,
          _that.uncommitted,
          _that.ahead,
          _that.behind,
          _that.upstream,
          _that.context,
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
      String folderId,
      String name,
      String path,
      bool git,
      String? branch,
      int? uncommitted,
      int? ahead,
      int? behind,
      String? upstream,
      RepoContext? context,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Folder() when $default != null:
        return $default(
          _that.folderId,
          _that.name,
          _that.path,
          _that.git,
          _that.branch,
          _that.uncommitted,
          _that.ahead,
          _that.behind,
          _that.upstream,
          _that.context,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Folder implements Folder {
  const _Folder({
    required this.folderId,
    required this.name,
    required this.path,
    required this.git,
    this.branch,
    this.uncommitted,
    this.ahead,
    this.behind,
    this.upstream,
    this.context,
  });
  factory _Folder.fromJson(Map<String, dynamic> json) => _$FolderFromJson(json);

  @override
  final String folderId;
  @override
  final String name;

  /// With the box user's home as `~`.
  @override
  final String path;
  @override
  final bool git;
  @override
  final String? branch;

  /// Changes not committed in the main checkout.
  @override
  final int? uncommitted;

  /// Commits of the main branch not on its upstream: commits to push.
  @override
  final int? ahead;
  @override
  final int? behind;
  @override
  final String? upstream;
  @override
  final RepoContext? context;

  /// Create a copy of Folder
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$FolderCopyWith<_Folder> get copyWith => __$FolderCopyWithImpl<_Folder>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$FolderToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Folder &&
            (identical(other.folderId, folderId) || other.folderId == folderId) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.git, git) || other.git == git) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.uncommitted, uncommitted) || other.uncommitted == uncommitted) &&
            (identical(other.ahead, ahead) || other.ahead == ahead) &&
            (identical(other.behind, behind) || other.behind == behind) &&
            (identical(other.upstream, upstream) || other.upstream == upstream) &&
            (identical(other.context, context) || other.context == context));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, folderId, name, path, git, branch, uncommitted, ahead, behind, upstream, context);
  }

  @override
  String toString() {
    return 'Folder(folderId: $folderId, name: $name, path: $path, git: $git, branch: $branch, uncommitted: $uncommitted, ahead: $ahead, behind: $behind, upstream: $upstream, context: $context)';
  }
}

/// @nodoc
abstract mixin class _$FolderCopyWith<$Res> implements $FolderCopyWith<$Res> {
  factory _$FolderCopyWith(_Folder value, $Res Function(_Folder) _then) = __$FolderCopyWithImpl;
  @override
  @useResult
  $Res call({
    String folderId,
    String name,
    String path,
    bool git,
    String? branch,
    int? uncommitted,
    int? ahead,
    int? behind,
    String? upstream,
    RepoContext? context,
  });

  @override
  $RepoContextCopyWith<$Res>? get context;
}

/// @nodoc
class __$FolderCopyWithImpl<$Res> implements _$FolderCopyWith<$Res> {
  __$FolderCopyWithImpl(this._self, this._then);

  final _Folder _self;
  final $Res Function(_Folder) _then;

  /// Create a copy of Folder
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? folderId = null,
    Object? name = null,
    Object? path = null,
    Object? git = null,
    Object? branch = freezed,
    Object? uncommitted = freezed,
    Object? ahead = freezed,
    Object? behind = freezed,
    Object? upstream = freezed,
    Object? context = freezed,
  }) {
    return _then(
      _Folder(
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        git: null == git
            ? _self.git
            : git // ignore: cast_nullable_to_non_nullable
                  as bool,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        uncommitted: freezed == uncommitted
            ? _self.uncommitted
            : uncommitted // ignore: cast_nullable_to_non_nullable
                  as int?,
        ahead: freezed == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int?,
        behind: freezed == behind
            ? _self.behind
            : behind // ignore: cast_nullable_to_non_nullable
                  as int?,
        upstream: freezed == upstream
            ? _self.upstream
            : upstream // ignore: cast_nullable_to_non_nullable
                  as String?,
        context: freezed == context
            ? _self.context
            : context // ignore: cast_nullable_to_non_nullable
                  as RepoContext?,
      ),
    );
  }

  /// Create a copy of Folder
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $RepoContextCopyWith<$Res>? get context {
    if (_self.context == null) {
      return null;
    }

    return $RepoContextCopyWith<$Res>(_self.context!, (value) {
      return _then(_self.copyWith(context: value));
    });
  }
}

/// @nodoc
mixin _$RepoContext {
  @JsonKey(unknownEnumValue: RepoContextState.unknown)
  RepoContextState get state;
  @NullableTimestampConverter()
  DateTime? get writtenAt;

  /// Create a copy of RepoContext
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RepoContextCopyWith<RepoContext> get copyWith =>
      _$RepoContextCopyWithImpl<RepoContext>(this as RepoContext, _$identity);

  /// Serializes this RepoContext to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RepoContext;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RepoContext &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.writtenAt, _this.writtenAt) || other.writtenAt == _this.writtenAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RepoContext;
    return Object.hash(runtimeType, _this.state, _this.writtenAt);
  }

  @override
  String toString() {
    final _this = this as RepoContext;
    return 'RepoContext(state: ${_this.state}, writtenAt: ${_this.writtenAt})';
  }
}

/// @nodoc
abstract mixin class $RepoContextCopyWith<$Res> {
  factory $RepoContextCopyWith(RepoContext value, $Res Function(RepoContext) _then) = _$RepoContextCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
    @NullableTimestampConverter() DateTime? writtenAt,
  });
}

/// @nodoc
class _$RepoContextCopyWithImpl<$Res> implements $RepoContextCopyWith<$Res> {
  _$RepoContextCopyWithImpl(this._self, this._then);

  final RepoContext _self;
  final $Res Function(RepoContext) _then;

  /// Create a copy of RepoContext
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? state = null, Object? writtenAt = freezed}) {
    return _then(
      RepoContext(
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as RepoContextState,
        writtenAt: freezed == writtenAt
            ? _self.writtenAt
            : writtenAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RepoContext].
extension RepoContextPatterns on RepoContext {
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
    TResult Function(_RepoContext value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RepoContext() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_RepoContext value) $default) {
    final _that = this;
    switch (_that) {
      case _RepoContext():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RepoContext value)? $default) {
    final _that = this;
    switch (_that) {
      case _RepoContext() when $default != null:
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
      @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
      @NullableTimestampConverter() DateTime? writtenAt,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RepoContext() when $default != null:
        return $default(_that.state, _that.writtenAt);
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
      @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
      @NullableTimestampConverter() DateTime? writtenAt,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RepoContext():
        return $default(_that.state, _that.writtenAt);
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
      @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
      @NullableTimestampConverter() DateTime? writtenAt,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RepoContext() when $default != null:
        return $default(_that.state, _that.writtenAt);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RepoContext implements RepoContext {
  const _RepoContext({
    @JsonKey(unknownEnumValue: RepoContextState.unknown) required this.state,
    @NullableTimestampConverter() this.writtenAt,
  });
  factory _RepoContext.fromJson(Map<String, dynamic> json) => _$RepoContextFromJson(json);

  @override
  @JsonKey(unknownEnumValue: RepoContextState.unknown)
  final RepoContextState state;
  @override
  @NullableTimestampConverter()
  final DateTime? writtenAt;

  /// Create a copy of RepoContext
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RepoContextCopyWith<_RepoContext> get copyWith => __$RepoContextCopyWithImpl<_RepoContext>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RepoContextToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RepoContext &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.writtenAt, writtenAt) || other.writtenAt == writtenAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, state, writtenAt);
  }

  @override
  String toString() {
    return 'RepoContext(state: $state, writtenAt: $writtenAt)';
  }
}

/// @nodoc
abstract mixin class _$RepoContextCopyWith<$Res> implements $RepoContextCopyWith<$Res> {
  factory _$RepoContextCopyWith(_RepoContext value, $Res Function(_RepoContext) _then) = __$RepoContextCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
    @NullableTimestampConverter() DateTime? writtenAt,
  });
}

/// @nodoc
class __$RepoContextCopyWithImpl<$Res> implements _$RepoContextCopyWith<$Res> {
  __$RepoContextCopyWithImpl(this._self, this._then);

  final _RepoContext _self;
  final $Res Function(_RepoContext) _then;

  /// Create a copy of RepoContext
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? state = null, Object? writtenAt = freezed}) {
    return _then(
      _RepoContext(
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as RepoContextState,
        writtenAt: freezed == writtenAt
            ? _self.writtenAt
            : writtenAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}
