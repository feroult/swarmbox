// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'previews.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PreviewList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  List<Preview> get previews;

  /// Create a copy of PreviewList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PreviewListCopyWith<PreviewList> get copyWith =>
      _$PreviewListCopyWithImpl<PreviewList>(this as PreviewList, _$identity);

  /// Serializes this PreviewList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PreviewList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PreviewList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            const DeepCollectionEquality().equals(other.previews, _this.previews));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PreviewList;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, const DeepCollectionEquality().hash(_this.previews));
  }

  @override
  String toString() {
    final _this = this as PreviewList;
    return 'PreviewList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, previews: ${_this.previews})';
  }
}

/// @nodoc
abstract mixin class $PreviewListCopyWith<$Res> {
  factory $PreviewListCopyWith(PreviewList value, $Res Function(PreviewList) _then) = _$PreviewListCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<Preview> previews});
}

/// @nodoc
class _$PreviewListCopyWithImpl<$Res> implements $PreviewListCopyWith<$Res> {
  _$PreviewListCopyWithImpl(this._self, this._then);

  final PreviewList _self;
  final $Res Function(PreviewList) _then;

  /// Create a copy of PreviewList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? previews = null}) {
    return _then(
      PreviewList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        previews: null == previews
            ? _self.previews
            : previews // ignore: cast_nullable_to_non_nullable
                  as List<Preview>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PreviewList].
extension PreviewListPatterns on PreviewList {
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
    TResult Function(_PreviewList value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PreviewList value) $default) {
    final _that = this;
    switch (_that) {
      case _PreviewList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PreviewList value)? $default) {
    final _that = this;
    switch (_that) {
      case _PreviewList() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<Preview> previews)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.previews);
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<Preview> previews)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PreviewList():
        return $default(_that.serverTime, _that.seq, _that.previews);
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
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<Preview> previews)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PreviewList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.previews);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PreviewList implements PreviewList {
  const _PreviewList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    List<Preview> previews = const <Preview>[],
  }) : _previews = previews;
  factory _PreviewList.fromJson(Map<String, dynamic> json) => _$PreviewListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  final List<Preview> _previews;
  @override
  @JsonKey()
  List<Preview> get previews {
    if (_previews is EqualUnmodifiableListView) return _previews;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_previews);
  }

  /// Create a copy of PreviewList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PreviewListCopyWith<_PreviewList> get copyWith => __$PreviewListCopyWithImpl<_PreviewList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PreviewListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PreviewList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            const DeepCollectionEquality().equals(other.previews, _previews));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, const DeepCollectionEquality().hash(_previews));
  }

  @override
  String toString() {
    return 'PreviewList(serverTime: $serverTime, seq: $seq, previews: $previews)';
  }
}

/// @nodoc
abstract mixin class _$PreviewListCopyWith<$Res> implements $PreviewListCopyWith<$Res> {
  factory _$PreviewListCopyWith(_PreviewList value, $Res Function(_PreviewList) _then) = __$PreviewListCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<Preview> previews});
}

/// @nodoc
class __$PreviewListCopyWithImpl<$Res> implements _$PreviewListCopyWith<$Res> {
  __$PreviewListCopyWithImpl(this._self, this._then);

  final _PreviewList _self;
  final $Res Function(_PreviewList) _then;

  /// Create a copy of PreviewList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? previews = null}) {
    return _then(
      _PreviewList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        previews: null == previews
            ? _self._previews
            : previews // ignore: cast_nullable_to_non_nullable
                  as List<Preview>,
      ),
    );
  }
}

/// @nodoc
mixin _$Preview {
  int get port;

  /// The name it was shared with.
  String? get name;

  /// Shared (it has public addresses), or only detected.
  bool get shared;
  @JsonKey(unknownEnumValue: PreviewState.unknown)
  PreviewState get state;
  int? get latencyMs;
  int? get httpStatus;

  /// The page's `<title>`.
  String? get title;
  PreviewUrls get urls;
  PreviewRepo? get repo;

  /// The program that listens (`vite`), never its arguments.
  String? get command;
  @NullableTimestampConverter()
  DateTime? get addedAt;

  /// Create a copy of Preview
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PreviewCopyWith<Preview> get copyWith => _$PreviewCopyWithImpl<Preview>(this as Preview, _$identity);

  /// Serializes this Preview to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Preview;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Preview &&
            (identical(other.port, _this.port) || other.port == _this.port) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.shared, _this.shared) || other.shared == _this.shared) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.latencyMs, _this.latencyMs) || other.latencyMs == _this.latencyMs) &&
            (identical(other.httpStatus, _this.httpStatus) || other.httpStatus == _this.httpStatus) &&
            (identical(other.title, _this.title) || other.title == _this.title) &&
            (identical(other.urls, _this.urls) || other.urls == _this.urls) &&
            (identical(other.repo, _this.repo) || other.repo == _this.repo) &&
            (identical(other.command, _this.command) || other.command == _this.command) &&
            (identical(other.addedAt, _this.addedAt) || other.addedAt == _this.addedAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Preview;
    return Object.hash(
      runtimeType,
      _this.port,
      _this.name,
      _this.shared,
      _this.state,
      _this.latencyMs,
      _this.httpStatus,
      _this.title,
      _this.urls,
      _this.repo,
      _this.command,
      _this.addedAt,
    );
  }

  @override
  String toString() {
    final _this = this as Preview;
    return 'Preview(port: ${_this.port}, name: ${_this.name}, shared: ${_this.shared}, state: ${_this.state}, latencyMs: ${_this.latencyMs}, httpStatus: ${_this.httpStatus}, title: ${_this.title}, urls: ${_this.urls}, repo: ${_this.repo}, command: ${_this.command}, addedAt: ${_this.addedAt})';
  }
}

/// @nodoc
abstract mixin class $PreviewCopyWith<$Res> {
  factory $PreviewCopyWith(Preview value, $Res Function(Preview) _then) = _$PreviewCopyWithImpl;
  @useResult
  $Res call({
    int port,
    String? name,
    bool shared,
    @JsonKey(unknownEnumValue: PreviewState.unknown) PreviewState state,
    int? latencyMs,
    int? httpStatus,
    String? title,
    PreviewUrls urls,
    PreviewRepo? repo,
    String? command,
    @NullableTimestampConverter() DateTime? addedAt,
  });

  $PreviewUrlsCopyWith<$Res> get urls;
  $PreviewRepoCopyWith<$Res>? get repo;
}

/// @nodoc
class _$PreviewCopyWithImpl<$Res> implements $PreviewCopyWith<$Res> {
  _$PreviewCopyWithImpl(this._self, this._then);

  final Preview _self;
  final $Res Function(Preview) _then;

  /// Create a copy of Preview
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? port = null,
    Object? name = freezed,
    Object? shared = null,
    Object? state = null,
    Object? latencyMs = freezed,
    Object? httpStatus = freezed,
    Object? title = freezed,
    Object? urls = null,
    Object? repo = freezed,
    Object? command = freezed,
    Object? addedAt = freezed,
  }) {
    return _then(
      Preview(
        port: null == port
            ? _self.port
            : port // ignore: cast_nullable_to_non_nullable
                  as int,
        name: freezed == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String?,
        shared: null == shared
            ? _self.shared
            : shared // ignore: cast_nullable_to_non_nullable
                  as bool,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as PreviewState,
        latencyMs: freezed == latencyMs
            ? _self.latencyMs
            : latencyMs // ignore: cast_nullable_to_non_nullable
                  as int?,
        httpStatus: freezed == httpStatus
            ? _self.httpStatus
            : httpStatus // ignore: cast_nullable_to_non_nullable
                  as int?,
        title: freezed == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String?,
        urls: null == urls
            ? _self.urls
            : urls // ignore: cast_nullable_to_non_nullable
                  as PreviewUrls,
        repo: freezed == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as PreviewRepo?,
        command: freezed == command
            ? _self.command
            : command // ignore: cast_nullable_to_non_nullable
                  as String?,
        addedAt: freezed == addedAt
            ? _self.addedAt
            : addedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }

  /// Create a copy of Preview
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PreviewUrlsCopyWith<$Res> get urls {
    return $PreviewUrlsCopyWith<$Res>(_self.urls, (value) {
      return _then(_self.copyWith(urls: value));
    });
  }

  /// Create a copy of Preview
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PreviewRepoCopyWith<$Res>? get repo {
    if (_self.repo == null) {
      return null;
    }

    return $PreviewRepoCopyWith<$Res>(_self.repo!, (value) {
      return _then(_self.copyWith(repo: value));
    });
  }
}

/// Adds pattern-matching-related methods to [Preview].
extension PreviewPatterns on Preview {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Preview value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Preview() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Preview value) $default) {
    final _that = this;
    switch (_that) {
      case _Preview():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Preview value)? $default) {
    final _that = this;
    switch (_that) {
      case _Preview() when $default != null:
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
      int port,
      String? name,
      bool shared,
      @JsonKey(unknownEnumValue: PreviewState.unknown) PreviewState state,
      int? latencyMs,
      int? httpStatus,
      String? title,
      PreviewUrls urls,
      PreviewRepo? repo,
      String? command,
      @NullableTimestampConverter() DateTime? addedAt,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Preview() when $default != null:
        return $default(
          _that.port,
          _that.name,
          _that.shared,
          _that.state,
          _that.latencyMs,
          _that.httpStatus,
          _that.title,
          _that.urls,
          _that.repo,
          _that.command,
          _that.addedAt,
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
      int port,
      String? name,
      bool shared,
      @JsonKey(unknownEnumValue: PreviewState.unknown) PreviewState state,
      int? latencyMs,
      int? httpStatus,
      String? title,
      PreviewUrls urls,
      PreviewRepo? repo,
      String? command,
      @NullableTimestampConverter() DateTime? addedAt,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Preview():
        return $default(
          _that.port,
          _that.name,
          _that.shared,
          _that.state,
          _that.latencyMs,
          _that.httpStatus,
          _that.title,
          _that.urls,
          _that.repo,
          _that.command,
          _that.addedAt,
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
      int port,
      String? name,
      bool shared,
      @JsonKey(unknownEnumValue: PreviewState.unknown) PreviewState state,
      int? latencyMs,
      int? httpStatus,
      String? title,
      PreviewUrls urls,
      PreviewRepo? repo,
      String? command,
      @NullableTimestampConverter() DateTime? addedAt,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Preview() when $default != null:
        return $default(
          _that.port,
          _that.name,
          _that.shared,
          _that.state,
          _that.latencyMs,
          _that.httpStatus,
          _that.title,
          _that.urls,
          _that.repo,
          _that.command,
          _that.addedAt,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Preview extends Preview {
  const _Preview({
    required this.port,
    this.name,
    required this.shared,
    @JsonKey(unknownEnumValue: PreviewState.unknown) required this.state,
    this.latencyMs,
    this.httpStatus,
    this.title,
    required this.urls,
    this.repo,
    this.command,
    @NullableTimestampConverter() this.addedAt,
  }) : super._();
  factory _Preview.fromJson(Map<String, dynamic> json) => _$PreviewFromJson(json);

  @override
  final int port;

  /// The name it was shared with.
  @override
  final String? name;

  /// Shared (it has public addresses), or only detected.
  @override
  final bool shared;
  @override
  @JsonKey(unknownEnumValue: PreviewState.unknown)
  final PreviewState state;
  @override
  final int? latencyMs;
  @override
  final int? httpStatus;

  /// The page's `<title>`.
  @override
  final String? title;
  @override
  final PreviewUrls urls;
  @override
  final PreviewRepo? repo;

  /// The program that listens (`vite`), never its arguments.
  @override
  final String? command;
  @override
  @NullableTimestampConverter()
  final DateTime? addedAt;

  /// Create a copy of Preview
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PreviewCopyWith<_Preview> get copyWith => __$PreviewCopyWithImpl<_Preview>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PreviewToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Preview &&
            (identical(other.port, port) || other.port == port) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.shared, shared) || other.shared == shared) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.latencyMs, latencyMs) || other.latencyMs == latencyMs) &&
            (identical(other.httpStatus, httpStatus) || other.httpStatus == httpStatus) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.urls, urls) || other.urls == urls) &&
            (identical(other.repo, repo) || other.repo == repo) &&
            (identical(other.command, command) || other.command == command) &&
            (identical(other.addedAt, addedAt) || other.addedAt == addedAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      port,
      name,
      shared,
      state,
      latencyMs,
      httpStatus,
      title,
      urls,
      repo,
      command,
      addedAt,
    );
  }

  @override
  String toString() {
    return 'Preview(port: $port, name: $name, shared: $shared, state: $state, latencyMs: $latencyMs, httpStatus: $httpStatus, title: $title, urls: $urls, repo: $repo, command: $command, addedAt: $addedAt)';
  }
}

/// @nodoc
abstract mixin class _$PreviewCopyWith<$Res> implements $PreviewCopyWith<$Res> {
  factory _$PreviewCopyWith(_Preview value, $Res Function(_Preview) _then) = __$PreviewCopyWithImpl;
  @override
  @useResult
  $Res call({
    int port,
    String? name,
    bool shared,
    @JsonKey(unknownEnumValue: PreviewState.unknown) PreviewState state,
    int? latencyMs,
    int? httpStatus,
    String? title,
    PreviewUrls urls,
    PreviewRepo? repo,
    String? command,
    @NullableTimestampConverter() DateTime? addedAt,
  });

  @override
  $PreviewUrlsCopyWith<$Res> get urls;
  @override
  $PreviewRepoCopyWith<$Res>? get repo;
}

/// @nodoc
class __$PreviewCopyWithImpl<$Res> implements _$PreviewCopyWith<$Res> {
  __$PreviewCopyWithImpl(this._self, this._then);

  final _Preview _self;
  final $Res Function(_Preview) _then;

  /// Create a copy of Preview
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? port = null,
    Object? name = freezed,
    Object? shared = null,
    Object? state = null,
    Object? latencyMs = freezed,
    Object? httpStatus = freezed,
    Object? title = freezed,
    Object? urls = null,
    Object? repo = freezed,
    Object? command = freezed,
    Object? addedAt = freezed,
  }) {
    return _then(
      _Preview(
        port: null == port
            ? _self.port
            : port // ignore: cast_nullable_to_non_nullable
                  as int,
        name: freezed == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String?,
        shared: null == shared
            ? _self.shared
            : shared // ignore: cast_nullable_to_non_nullable
                  as bool,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as PreviewState,
        latencyMs: freezed == latencyMs
            ? _self.latencyMs
            : latencyMs // ignore: cast_nullable_to_non_nullable
                  as int?,
        httpStatus: freezed == httpStatus
            ? _self.httpStatus
            : httpStatus // ignore: cast_nullable_to_non_nullable
                  as int?,
        title: freezed == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String?,
        urls: null == urls
            ? _self.urls
            : urls // ignore: cast_nullable_to_non_nullable
                  as PreviewUrls,
        repo: freezed == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as PreviewRepo?,
        command: freezed == command
            ? _self.command
            : command // ignore: cast_nullable_to_non_nullable
                  as String?,
        addedAt: freezed == addedAt
            ? _self.addedAt
            : addedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }

  /// Create a copy of Preview
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PreviewUrlsCopyWith<$Res> get urls {
    return $PreviewUrlsCopyWith<$Res>(_self.urls, (value) {
      return _then(_self.copyWith(urls: value));
    });
  }

  /// Create a copy of Preview
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PreviewRepoCopyWith<$Res>? get repo {
    if (_self.repo == null) {
      return null;
    }

    return $PreviewRepoCopyWith<$Res>(_self.repo!, (value) {
      return _then(_self.copyWith(repo: value));
    });
  }
}

/// @nodoc
mixin _$PreviewUrls {
  List<String> get public;
  List<String> get local;

  /// Create a copy of PreviewUrls
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PreviewUrlsCopyWith<PreviewUrls> get copyWith =>
      _$PreviewUrlsCopyWithImpl<PreviewUrls>(this as PreviewUrls, _$identity);

  /// Serializes this PreviewUrls to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PreviewUrls;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PreviewUrls &&
            const DeepCollectionEquality().equals(other.public, _this.public) &&
            const DeepCollectionEquality().equals(other.local, _this.local));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PreviewUrls;
    return Object.hash(
      runtimeType,
      const DeepCollectionEquality().hash(_this.public),
      const DeepCollectionEquality().hash(_this.local),
    );
  }

  @override
  String toString() {
    final _this = this as PreviewUrls;
    return 'PreviewUrls(public: ${_this.public}, local: ${_this.local})';
  }
}

/// @nodoc
abstract mixin class $PreviewUrlsCopyWith<$Res> {
  factory $PreviewUrlsCopyWith(PreviewUrls value, $Res Function(PreviewUrls) _then) = _$PreviewUrlsCopyWithImpl;
  @useResult
  $Res call({List<String> public, List<String> local});
}

/// @nodoc
class _$PreviewUrlsCopyWithImpl<$Res> implements $PreviewUrlsCopyWith<$Res> {
  _$PreviewUrlsCopyWithImpl(this._self, this._then);

  final PreviewUrls _self;
  final $Res Function(PreviewUrls) _then;

  /// Create a copy of PreviewUrls
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? public = null, Object? local = null}) {
    return _then(
      PreviewUrls(
        public: null == public
            ? _self.public
            : public // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        local: null == local
            ? _self.local
            : local // ignore: cast_nullable_to_non_nullable
                  as List<String>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PreviewUrls].
extension PreviewUrlsPatterns on PreviewUrls {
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
    TResult Function(_PreviewUrls value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewUrls() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PreviewUrls value) $default) {
    final _that = this;
    switch (_that) {
      case _PreviewUrls():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PreviewUrls value)? $default) {
    final _that = this;
    switch (_that) {
      case _PreviewUrls() when $default != null:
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
    TResult Function(List<String> public, List<String> local)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewUrls() when $default != null:
        return $default(_that.public, _that.local);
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
  TResult when<TResult extends Object?>(TResult Function(List<String> public, List<String> local) $default) {
    final _that = this;
    switch (_that) {
      case _PreviewUrls():
        return $default(_that.public, _that.local);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(List<String> public, List<String> local)? $default) {
    final _that = this;
    switch (_that) {
      case _PreviewUrls() when $default != null:
        return $default(_that.public, _that.local);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PreviewUrls implements PreviewUrls {
  const _PreviewUrls({List<String> public = const <String>[], List<String> local = const <String>[]})
    : _public = public,
      _local = local;
  factory _PreviewUrls.fromJson(Map<String, dynamic> json) => _$PreviewUrlsFromJson(json);

  final List<String> _public;
  @override
  @JsonKey()
  List<String> get public {
    if (_public is EqualUnmodifiableListView) return _public;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_public);
  }

  final List<String> _local;
  @override
  @JsonKey()
  List<String> get local {
    if (_local is EqualUnmodifiableListView) return _local;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_local);
  }

  /// Create a copy of PreviewUrls
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PreviewUrlsCopyWith<_PreviewUrls> get copyWith => __$PreviewUrlsCopyWithImpl<_PreviewUrls>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PreviewUrlsToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PreviewUrls &&
            const DeepCollectionEquality().equals(other.public, _public) &&
            const DeepCollectionEquality().equals(other.local, _local));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      const DeepCollectionEquality().hash(_public),
      const DeepCollectionEquality().hash(_local),
    );
  }

  @override
  String toString() {
    return 'PreviewUrls(public: $public, local: $local)';
  }
}

/// @nodoc
abstract mixin class _$PreviewUrlsCopyWith<$Res> implements $PreviewUrlsCopyWith<$Res> {
  factory _$PreviewUrlsCopyWith(_PreviewUrls value, $Res Function(_PreviewUrls) _then) = __$PreviewUrlsCopyWithImpl;
  @override
  @useResult
  $Res call({List<String> public, List<String> local});
}

/// @nodoc
class __$PreviewUrlsCopyWithImpl<$Res> implements _$PreviewUrlsCopyWith<$Res> {
  __$PreviewUrlsCopyWithImpl(this._self, this._then);

  final _PreviewUrls _self;
  final $Res Function(_PreviewUrls) _then;

  /// Create a copy of PreviewUrls
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? public = null, Object? local = null}) {
    return _then(
      _PreviewUrls(
        public: null == public
            ? _self._public
            : public // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        local: null == local
            ? _self._local
            : local // ignore: cast_nullable_to_non_nullable
                  as List<String>,
      ),
    );
  }
}

/// @nodoc
mixin _$PreviewRepo {
  String get name;

  /// Its root, with the home as `~`.
  String get path;
  String? get branch;
  bool get isWorktree;

  /// Create a copy of PreviewRepo
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PreviewRepoCopyWith<PreviewRepo> get copyWith =>
      _$PreviewRepoCopyWithImpl<PreviewRepo>(this as PreviewRepo, _$identity);

  /// Serializes this PreviewRepo to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PreviewRepo;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PreviewRepo &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.isWorktree, _this.isWorktree) || other.isWorktree == _this.isWorktree));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PreviewRepo;
    return Object.hash(runtimeType, _this.name, _this.path, _this.branch, _this.isWorktree);
  }

  @override
  String toString() {
    final _this = this as PreviewRepo;
    return 'PreviewRepo(name: ${_this.name}, path: ${_this.path}, branch: ${_this.branch}, isWorktree: ${_this.isWorktree})';
  }
}

/// @nodoc
abstract mixin class $PreviewRepoCopyWith<$Res> {
  factory $PreviewRepoCopyWith(PreviewRepo value, $Res Function(PreviewRepo) _then) = _$PreviewRepoCopyWithImpl;
  @useResult
  $Res call({String name, String path, String? branch, bool isWorktree});
}

/// @nodoc
class _$PreviewRepoCopyWithImpl<$Res> implements $PreviewRepoCopyWith<$Res> {
  _$PreviewRepoCopyWithImpl(this._self, this._then);

  final PreviewRepo _self;
  final $Res Function(PreviewRepo) _then;

  /// Create a copy of PreviewRepo
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? name = null, Object? path = null, Object? branch = freezed, Object? isWorktree = null}) {
    return _then(
      PreviewRepo(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        isWorktree: null == isWorktree
            ? _self.isWorktree
            : isWorktree // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PreviewRepo].
extension PreviewRepoPatterns on PreviewRepo {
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
    TResult Function(_PreviewRepo value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewRepo() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PreviewRepo value) $default) {
    final _that = this;
    switch (_that) {
      case _PreviewRepo():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PreviewRepo value)? $default) {
    final _that = this;
    switch (_that) {
      case _PreviewRepo() when $default != null:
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
    TResult Function(String name, String path, String? branch, bool isWorktree)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewRepo() when $default != null:
        return $default(_that.name, _that.path, _that.branch, _that.isWorktree);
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
    TResult Function(String name, String path, String? branch, bool isWorktree) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PreviewRepo():
        return $default(_that.name, _that.path, _that.branch, _that.isWorktree);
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
    TResult? Function(String name, String path, String? branch, bool isWorktree)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PreviewRepo() when $default != null:
        return $default(_that.name, _that.path, _that.branch, _that.isWorktree);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PreviewRepo implements PreviewRepo {
  const _PreviewRepo({required this.name, required this.path, this.branch, required this.isWorktree});
  factory _PreviewRepo.fromJson(Map<String, dynamic> json) => _$PreviewRepoFromJson(json);

  @override
  final String name;

  /// Its root, with the home as `~`.
  @override
  final String path;
  @override
  final String? branch;
  @override
  final bool isWorktree;

  /// Create a copy of PreviewRepo
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PreviewRepoCopyWith<_PreviewRepo> get copyWith => __$PreviewRepoCopyWithImpl<_PreviewRepo>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PreviewRepoToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PreviewRepo &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.isWorktree, isWorktree) || other.isWorktree == isWorktree));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, name, path, branch, isWorktree);
  }

  @override
  String toString() {
    return 'PreviewRepo(name: $name, path: $path, branch: $branch, isWorktree: $isWorktree)';
  }
}

/// @nodoc
abstract mixin class _$PreviewRepoCopyWith<$Res> implements $PreviewRepoCopyWith<$Res> {
  factory _$PreviewRepoCopyWith(_PreviewRepo value, $Res Function(_PreviewRepo) _then) = __$PreviewRepoCopyWithImpl;
  @override
  @useResult
  $Res call({String name, String path, String? branch, bool isWorktree});
}

/// @nodoc
class __$PreviewRepoCopyWithImpl<$Res> implements _$PreviewRepoCopyWith<$Res> {
  __$PreviewRepoCopyWithImpl(this._self, this._then);

  final _PreviewRepo _self;
  final $Res Function(_PreviewRepo) _then;

  /// Create a copy of PreviewRepo
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? name = null, Object? path = null, Object? branch = freezed, Object? isWorktree = null}) {
    return _then(
      _PreviewRepo(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        isWorktree: null == isWorktree
            ? _self.isWorktree
            : isWorktree // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}
