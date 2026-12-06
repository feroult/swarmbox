// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'writes.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PreviewShareResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  int get port;
  String? get name;
  PreviewUrls get urls;

  /// Create a copy of PreviewShareResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PreviewShareResultCopyWith<PreviewShareResult> get copyWith =>
      _$PreviewShareResultCopyWithImpl<PreviewShareResult>(this as PreviewShareResult, _$identity);

  /// Serializes this PreviewShareResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PreviewShareResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PreviewShareResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.port, _this.port) || other.port == _this.port) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.urls, _this.urls) || other.urls == _this.urls));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PreviewShareResult;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, _this.ok, _this.port, _this.name, _this.urls);
  }

  @override
  String toString() {
    final _this = this as PreviewShareResult;
    return 'PreviewShareResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, port: ${_this.port}, name: ${_this.name}, urls: ${_this.urls})';
  }
}

/// @nodoc
abstract mixin class $PreviewShareResultCopyWith<$Res> {
  factory $PreviewShareResultCopyWith(PreviewShareResult value, $Res Function(PreviewShareResult) _then) =
      _$PreviewShareResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    int port,
    String? name,
    PreviewUrls urls,
  });

  $PreviewUrlsCopyWith<$Res> get urls;
}

/// @nodoc
class _$PreviewShareResultCopyWithImpl<$Res> implements $PreviewShareResultCopyWith<$Res> {
  _$PreviewShareResultCopyWithImpl(this._self, this._then);

  final PreviewShareResult _self;
  final $Res Function(PreviewShareResult) _then;

  /// Create a copy of PreviewShareResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? port = null,
    Object? name = freezed,
    Object? urls = null,
  }) {
    return _then(
      PreviewShareResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        port: null == port
            ? _self.port
            : port // ignore: cast_nullable_to_non_nullable
                  as int,
        name: freezed == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String?,
        urls: null == urls
            ? _self.urls
            : urls // ignore: cast_nullable_to_non_nullable
                  as PreviewUrls,
      ),
    );
  }

  /// Create a copy of PreviewShareResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PreviewUrlsCopyWith<$Res> get urls {
    return $PreviewUrlsCopyWith<$Res>(_self.urls, (value) {
      return _then(_self.copyWith(urls: value));
    });
  }
}

/// Adds pattern-matching-related methods to [PreviewShareResult].
extension PreviewShareResultPatterns on PreviewShareResult {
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
    TResult Function(_PreviewShareResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewShareResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PreviewShareResult value) $default) {
    final _that = this;
    switch (_that) {
      case _PreviewShareResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PreviewShareResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _PreviewShareResult() when $default != null:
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      int port,
      String? name,
      PreviewUrls urls,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewShareResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.port, _that.name, _that.urls);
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      int port,
      String? name,
      PreviewUrls urls,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PreviewShareResult():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.port, _that.name, _that.urls);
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      int port,
      String? name,
      PreviewUrls urls,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PreviewShareResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.port, _that.name, _that.urls);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PreviewShareResult implements PreviewShareResult {
  const _PreviewShareResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.port,
    this.name,
    required this.urls,
  });
  factory _PreviewShareResult.fromJson(Map<String, dynamic> json) => _$PreviewShareResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final int port;
  @override
  final String? name;
  @override
  final PreviewUrls urls;

  /// Create a copy of PreviewShareResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PreviewShareResultCopyWith<_PreviewShareResult> get copyWith =>
      __$PreviewShareResultCopyWithImpl<_PreviewShareResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PreviewShareResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PreviewShareResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.port, port) || other.port == port) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.urls, urls) || other.urls == urls));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, port, name, urls);
  }

  @override
  String toString() {
    return 'PreviewShareResult(serverTime: $serverTime, seq: $seq, ok: $ok, port: $port, name: $name, urls: $urls)';
  }
}

/// @nodoc
abstract mixin class _$PreviewShareResultCopyWith<$Res> implements $PreviewShareResultCopyWith<$Res> {
  factory _$PreviewShareResultCopyWith(_PreviewShareResult value, $Res Function(_PreviewShareResult) _then) =
      __$PreviewShareResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    int port,
    String? name,
    PreviewUrls urls,
  });

  @override
  $PreviewUrlsCopyWith<$Res> get urls;
}

/// @nodoc
class __$PreviewShareResultCopyWithImpl<$Res> implements _$PreviewShareResultCopyWith<$Res> {
  __$PreviewShareResultCopyWithImpl(this._self, this._then);

  final _PreviewShareResult _self;
  final $Res Function(_PreviewShareResult) _then;

  /// Create a copy of PreviewShareResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? port = null,
    Object? name = freezed,
    Object? urls = null,
  }) {
    return _then(
      _PreviewShareResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        port: null == port
            ? _self.port
            : port // ignore: cast_nullable_to_non_nullable
                  as int,
        name: freezed == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String?,
        urls: null == urls
            ? _self.urls
            : urls // ignore: cast_nullable_to_non_nullable
                  as PreviewUrls,
      ),
    );
  }

  /// Create a copy of PreviewShareResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PreviewUrlsCopyWith<$Res> get urls {
    return $PreviewUrlsCopyWith<$Res>(_self.urls, (value) {
      return _then(_self.copyWith(urls: value));
    });
  }
}

/// @nodoc
mixin _$RemovePreviewRequest {
  @JsonKey(includeIfNull: false)
  bool? get confirm;

  /// Create a copy of RemovePreviewRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RemovePreviewRequestCopyWith<RemovePreviewRequest> get copyWith =>
      _$RemovePreviewRequestCopyWithImpl<RemovePreviewRequest>(this as RemovePreviewRequest, _$identity);

  /// Serializes this RemovePreviewRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RemovePreviewRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RemovePreviewRequest &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RemovePreviewRequest;
    return Object.hash(runtimeType, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as RemovePreviewRequest;
    return 'RemovePreviewRequest(confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $RemovePreviewRequestCopyWith<$Res> {
  factory $RemovePreviewRequestCopyWith(RemovePreviewRequest value, $Res Function(RemovePreviewRequest) _then) =
      _$RemovePreviewRequestCopyWithImpl;
  @useResult
  $Res call({@JsonKey(includeIfNull: false) bool? confirm});
}

/// @nodoc
class _$RemovePreviewRequestCopyWithImpl<$Res> implements $RemovePreviewRequestCopyWith<$Res> {
  _$RemovePreviewRequestCopyWithImpl(this._self, this._then);

  final RemovePreviewRequest _self;
  final $Res Function(RemovePreviewRequest) _then;

  /// Create a copy of RemovePreviewRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? confirm = freezed}) {
    return _then(
      RemovePreviewRequest(
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RemovePreviewRequest].
extension RemovePreviewRequestPatterns on RemovePreviewRequest {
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
    TResult Function(_RemovePreviewRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RemovePreviewRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_RemovePreviewRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _RemovePreviewRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RemovePreviewRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _RemovePreviewRequest() when $default != null:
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
    TResult Function(@JsonKey(includeIfNull: false) bool? confirm)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RemovePreviewRequest() when $default != null:
        return $default(_that.confirm);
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
  TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeIfNull: false) bool? confirm) $default) {
    final _that = this;
    switch (_that) {
      case _RemovePreviewRequest():
        return $default(_that.confirm);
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
    TResult? Function(@JsonKey(includeIfNull: false) bool? confirm)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RemovePreviewRequest() when $default != null:
        return $default(_that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RemovePreviewRequest implements RemovePreviewRequest {
  const _RemovePreviewRequest({@JsonKey(includeIfNull: false) this.confirm});
  factory _RemovePreviewRequest.fromJson(Map<String, dynamic> json) => _$RemovePreviewRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final bool? confirm;

  /// Create a copy of RemovePreviewRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RemovePreviewRequestCopyWith<_RemovePreviewRequest> get copyWith =>
      __$RemovePreviewRequestCopyWithImpl<_RemovePreviewRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RemovePreviewRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RemovePreviewRequest &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, confirm);
  }

  @override
  String toString() {
    return 'RemovePreviewRequest(confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$RemovePreviewRequestCopyWith<$Res> implements $RemovePreviewRequestCopyWith<$Res> {
  factory _$RemovePreviewRequestCopyWith(_RemovePreviewRequest value, $Res Function(_RemovePreviewRequest) _then) =
      __$RemovePreviewRequestCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(includeIfNull: false) bool? confirm});
}

/// @nodoc
class __$RemovePreviewRequestCopyWithImpl<$Res> implements _$RemovePreviewRequestCopyWith<$Res> {
  __$RemovePreviewRequestCopyWithImpl(this._self, this._then);

  final _RemovePreviewRequest _self;
  final $Res Function(_RemovePreviewRequest) _then;

  /// Create a copy of RemovePreviewRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? confirm = freezed}) {
    return _then(
      _RemovePreviewRequest(
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$PreviewRemoveResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  List<int> get removed;

  /// Create a copy of PreviewRemoveResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PreviewRemoveResultCopyWith<PreviewRemoveResult> get copyWith =>
      _$PreviewRemoveResultCopyWithImpl<PreviewRemoveResult>(this as PreviewRemoveResult, _$identity);

  /// Serializes this PreviewRemoveResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PreviewRemoveResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PreviewRemoveResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            const DeepCollectionEquality().equals(other.removed, _this.removed));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PreviewRemoveResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.ok,
      const DeepCollectionEquality().hash(_this.removed),
    );
  }

  @override
  String toString() {
    final _this = this as PreviewRemoveResult;
    return 'PreviewRemoveResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, removed: ${_this.removed})';
  }
}

/// @nodoc
abstract mixin class $PreviewRemoveResultCopyWith<$Res> {
  factory $PreviewRemoveResultCopyWith(PreviewRemoveResult value, $Res Function(PreviewRemoveResult) _then) =
      _$PreviewRemoveResultCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, List<int> removed});
}

/// @nodoc
class _$PreviewRemoveResultCopyWithImpl<$Res> implements $PreviewRemoveResultCopyWith<$Res> {
  _$PreviewRemoveResultCopyWithImpl(this._self, this._then);

  final PreviewRemoveResult _self;
  final $Res Function(PreviewRemoveResult) _then;

  /// Create a copy of PreviewRemoveResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? ok = null, Object? removed = null}) {
    return _then(
      PreviewRemoveResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        removed: null == removed
            ? _self.removed
            : removed // ignore: cast_nullable_to_non_nullable
                  as List<int>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PreviewRemoveResult].
extension PreviewRemoveResultPatterns on PreviewRemoveResult {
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
    TResult Function(_PreviewRemoveResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewRemoveResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PreviewRemoveResult value) $default) {
    final _that = this;
    switch (_that) {
      case _PreviewRemoveResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PreviewRemoveResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _PreviewRemoveResult() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, List<int> removed)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PreviewRemoveResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.removed);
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, List<int> removed)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PreviewRemoveResult():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.removed);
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
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, List<int> removed)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PreviewRemoveResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.removed);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PreviewRemoveResult implements PreviewRemoveResult {
  const _PreviewRemoveResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    List<int> removed = const <int>[],
  }) : _removed = removed;
  factory _PreviewRemoveResult.fromJson(Map<String, dynamic> json) => _$PreviewRemoveResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  final List<int> _removed;
  @override
  @JsonKey()
  List<int> get removed {
    if (_removed is EqualUnmodifiableListView) return _removed;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_removed);
  }

  /// Create a copy of PreviewRemoveResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PreviewRemoveResultCopyWith<_PreviewRemoveResult> get copyWith =>
      __$PreviewRemoveResultCopyWithImpl<_PreviewRemoveResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PreviewRemoveResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PreviewRemoveResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            const DeepCollectionEquality().equals(other.removed, _removed));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, const DeepCollectionEquality().hash(_removed));
  }

  @override
  String toString() {
    return 'PreviewRemoveResult(serverTime: $serverTime, seq: $seq, ok: $ok, removed: $removed)';
  }
}

/// @nodoc
abstract mixin class _$PreviewRemoveResultCopyWith<$Res> implements $PreviewRemoveResultCopyWith<$Res> {
  factory _$PreviewRemoveResultCopyWith(_PreviewRemoveResult value, $Res Function(_PreviewRemoveResult) _then) =
      __$PreviewRemoveResultCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, List<int> removed});
}

/// @nodoc
class __$PreviewRemoveResultCopyWithImpl<$Res> implements _$PreviewRemoveResultCopyWith<$Res> {
  __$PreviewRemoveResultCopyWithImpl(this._self, this._then);

  final _PreviewRemoveResult _self;
  final $Res Function(_PreviewRemoveResult) _then;

  /// Create a copy of PreviewRemoveResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? ok = null, Object? removed = null}) {
    return _then(
      _PreviewRemoveResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        removed: null == removed
            ? _self._removed
            : removed // ignore: cast_nullable_to_non_nullable
                  as List<int>,
      ),
    );
  }
}

/// @nodoc
mixin _$RenameParkedRequest {
  String get title;

  /// Create a copy of RenameParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RenameParkedRequestCopyWith<RenameParkedRequest> get copyWith =>
      _$RenameParkedRequestCopyWithImpl<RenameParkedRequest>(this as RenameParkedRequest, _$identity);

  /// Serializes this RenameParkedRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RenameParkedRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RenameParkedRequest &&
            (identical(other.title, _this.title) || other.title == _this.title));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RenameParkedRequest;
    return Object.hash(runtimeType, _this.title);
  }

  @override
  String toString() {
    final _this = this as RenameParkedRequest;
    return 'RenameParkedRequest(title: ${_this.title})';
  }
}

/// @nodoc
abstract mixin class $RenameParkedRequestCopyWith<$Res> {
  factory $RenameParkedRequestCopyWith(RenameParkedRequest value, $Res Function(RenameParkedRequest) _then) =
      _$RenameParkedRequestCopyWithImpl;
  @useResult
  $Res call({String title});
}

/// @nodoc
class _$RenameParkedRequestCopyWithImpl<$Res> implements $RenameParkedRequestCopyWith<$Res> {
  _$RenameParkedRequestCopyWithImpl(this._self, this._then);

  final RenameParkedRequest _self;
  final $Res Function(RenameParkedRequest) _then;

  /// Create a copy of RenameParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? title = null}) {
    return _then(
      RenameParkedRequest(
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RenameParkedRequest].
extension RenameParkedRequestPatterns on RenameParkedRequest {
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
    TResult Function(_RenameParkedRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RenameParkedRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_RenameParkedRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _RenameParkedRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RenameParkedRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _RenameParkedRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String title)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _RenameParkedRequest() when $default != null:
        return $default(_that.title);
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
  TResult when<TResult extends Object?>(TResult Function(String title) $default) {
    final _that = this;
    switch (_that) {
      case _RenameParkedRequest():
        return $default(_that.title);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String title)? $default) {
    final _that = this;
    switch (_that) {
      case _RenameParkedRequest() when $default != null:
        return $default(_that.title);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RenameParkedRequest implements RenameParkedRequest {
  const _RenameParkedRequest({required this.title});
  factory _RenameParkedRequest.fromJson(Map<String, dynamic> json) => _$RenameParkedRequestFromJson(json);

  @override
  final String title;

  /// Create a copy of RenameParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RenameParkedRequestCopyWith<_RenameParkedRequest> get copyWith =>
      __$RenameParkedRequestCopyWithImpl<_RenameParkedRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RenameParkedRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RenameParkedRequest &&
            (identical(other.title, title) || other.title == title));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, title);
  }

  @override
  String toString() {
    return 'RenameParkedRequest(title: $title)';
  }
}

/// @nodoc
abstract mixin class _$RenameParkedRequestCopyWith<$Res> implements $RenameParkedRequestCopyWith<$Res> {
  factory _$RenameParkedRequestCopyWith(_RenameParkedRequest value, $Res Function(_RenameParkedRequest) _then) =
      __$RenameParkedRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String title});
}

/// @nodoc
class __$RenameParkedRequestCopyWithImpl<$Res> implements _$RenameParkedRequestCopyWith<$Res> {
  __$RenameParkedRequestCopyWithImpl(this._self, this._then);

  final _RenameParkedRequest _self;
  final $Res Function(_RenameParkedRequest) _then;

  /// Create a copy of RenameParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? title = null}) {
    return _then(
      _RenameParkedRequest(
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$ForgetParkedRequest {
  bool get confirm;

  /// Create a copy of ForgetParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ForgetParkedRequestCopyWith<ForgetParkedRequest> get copyWith =>
      _$ForgetParkedRequestCopyWithImpl<ForgetParkedRequest>(this as ForgetParkedRequest, _$identity);

  /// Serializes this ForgetParkedRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ForgetParkedRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ForgetParkedRequest &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ForgetParkedRequest;
    return Object.hash(runtimeType, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as ForgetParkedRequest;
    return 'ForgetParkedRequest(confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $ForgetParkedRequestCopyWith<$Res> {
  factory $ForgetParkedRequestCopyWith(ForgetParkedRequest value, $Res Function(ForgetParkedRequest) _then) =
      _$ForgetParkedRequestCopyWithImpl;
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class _$ForgetParkedRequestCopyWithImpl<$Res> implements $ForgetParkedRequestCopyWith<$Res> {
  _$ForgetParkedRequestCopyWithImpl(this._self, this._then);

  final ForgetParkedRequest _self;
  final $Res Function(ForgetParkedRequest) _then;

  /// Create a copy of ForgetParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? confirm = null}) {
    return _then(
      ForgetParkedRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ForgetParkedRequest].
extension ForgetParkedRequestPatterns on ForgetParkedRequest {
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
    TResult Function(_ForgetParkedRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ForgetParkedRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ForgetParkedRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _ForgetParkedRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ForgetParkedRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _ForgetParkedRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(bool confirm)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _ForgetParkedRequest() when $default != null:
        return $default(_that.confirm);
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
  TResult when<TResult extends Object?>(TResult Function(bool confirm) $default) {
    final _that = this;
    switch (_that) {
      case _ForgetParkedRequest():
        return $default(_that.confirm);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(bool confirm)? $default) {
    final _that = this;
    switch (_that) {
      case _ForgetParkedRequest() when $default != null:
        return $default(_that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ForgetParkedRequest implements ForgetParkedRequest {
  const _ForgetParkedRequest({this.confirm = true});
  factory _ForgetParkedRequest.fromJson(Map<String, dynamic> json) => _$ForgetParkedRequestFromJson(json);

  @override
  @JsonKey()
  final bool confirm;

  /// Create a copy of ForgetParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ForgetParkedRequestCopyWith<_ForgetParkedRequest> get copyWith =>
      __$ForgetParkedRequestCopyWithImpl<_ForgetParkedRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ForgetParkedRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ForgetParkedRequest &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, confirm);
  }

  @override
  String toString() {
    return 'ForgetParkedRequest(confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$ForgetParkedRequestCopyWith<$Res> implements $ForgetParkedRequestCopyWith<$Res> {
  factory _$ForgetParkedRequestCopyWith(_ForgetParkedRequest value, $Res Function(_ForgetParkedRequest) _then) =
      __$ForgetParkedRequestCopyWithImpl;
  @override
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class __$ForgetParkedRequestCopyWithImpl<$Res> implements _$ForgetParkedRequestCopyWith<$Res> {
  __$ForgetParkedRequestCopyWithImpl(this._self, this._then);

  final _ForgetParkedRequest _self;
  final $Res Function(_ForgetParkedRequest) _then;

  /// Create a copy of ForgetParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? confirm = null}) {
    return _then(
      _ForgetParkedRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$CommitWorktreeRequest {
  @JsonKey(includeIfNull: false)
  MergeWorktreeRequest? get thenMerge;

  /// Create a copy of CommitWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CommitWorktreeRequestCopyWith<CommitWorktreeRequest> get copyWith =>
      _$CommitWorktreeRequestCopyWithImpl<CommitWorktreeRequest>(this as CommitWorktreeRequest, _$identity);

  /// Serializes this CommitWorktreeRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as CommitWorktreeRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CommitWorktreeRequest &&
            (identical(other.thenMerge, _this.thenMerge) || other.thenMerge == _this.thenMerge));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as CommitWorktreeRequest;
    return Object.hash(runtimeType, _this.thenMerge);
  }

  @override
  String toString() {
    final _this = this as CommitWorktreeRequest;
    return 'CommitWorktreeRequest(thenMerge: ${_this.thenMerge})';
  }
}

/// @nodoc
abstract mixin class $CommitWorktreeRequestCopyWith<$Res> {
  factory $CommitWorktreeRequestCopyWith(CommitWorktreeRequest value, $Res Function(CommitWorktreeRequest) _then) =
      _$CommitWorktreeRequestCopyWithImpl;
  @useResult
  $Res call({@JsonKey(includeIfNull: false) MergeWorktreeRequest? thenMerge});

  $MergeWorktreeRequestCopyWith<$Res>? get thenMerge;
}

/// @nodoc
class _$CommitWorktreeRequestCopyWithImpl<$Res> implements $CommitWorktreeRequestCopyWith<$Res> {
  _$CommitWorktreeRequestCopyWithImpl(this._self, this._then);

  final CommitWorktreeRequest _self;
  final $Res Function(CommitWorktreeRequest) _then;

  /// Create a copy of CommitWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? thenMerge = freezed}) {
    return _then(
      CommitWorktreeRequest(
        thenMerge: freezed == thenMerge
            ? _self.thenMerge
            : thenMerge // ignore: cast_nullable_to_non_nullable
                  as MergeWorktreeRequest?,
      ),
    );
  }

  /// Create a copy of CommitWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $MergeWorktreeRequestCopyWith<$Res>? get thenMerge {
    if (_self.thenMerge == null) {
      return null;
    }

    return $MergeWorktreeRequestCopyWith<$Res>(_self.thenMerge!, (value) {
      return _then(_self.copyWith(thenMerge: value));
    });
  }
}

/// Adds pattern-matching-related methods to [CommitWorktreeRequest].
extension CommitWorktreeRequestPatterns on CommitWorktreeRequest {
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
    TResult Function(_CommitWorktreeRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CommitWorktreeRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_CommitWorktreeRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _CommitWorktreeRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_CommitWorktreeRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _CommitWorktreeRequest() when $default != null:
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
    TResult Function(@JsonKey(includeIfNull: false) MergeWorktreeRequest? thenMerge)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CommitWorktreeRequest() when $default != null:
        return $default(_that.thenMerge);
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
    TResult Function(@JsonKey(includeIfNull: false) MergeWorktreeRequest? thenMerge) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CommitWorktreeRequest():
        return $default(_that.thenMerge);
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
    TResult? Function(@JsonKey(includeIfNull: false) MergeWorktreeRequest? thenMerge)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CommitWorktreeRequest() when $default != null:
        return $default(_that.thenMerge);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _CommitWorktreeRequest implements CommitWorktreeRequest {
  const _CommitWorktreeRequest({@JsonKey(includeIfNull: false) this.thenMerge});
  factory _CommitWorktreeRequest.fromJson(Map<String, dynamic> json) => _$CommitWorktreeRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final MergeWorktreeRequest? thenMerge;

  /// Create a copy of CommitWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CommitWorktreeRequestCopyWith<_CommitWorktreeRequest> get copyWith =>
      __$CommitWorktreeRequestCopyWithImpl<_CommitWorktreeRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$CommitWorktreeRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CommitWorktreeRequest &&
            (identical(other.thenMerge, thenMerge) || other.thenMerge == thenMerge));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, thenMerge);
  }

  @override
  String toString() {
    return 'CommitWorktreeRequest(thenMerge: $thenMerge)';
  }
}

/// @nodoc
abstract mixin class _$CommitWorktreeRequestCopyWith<$Res> implements $CommitWorktreeRequestCopyWith<$Res> {
  factory _$CommitWorktreeRequestCopyWith(_CommitWorktreeRequest value, $Res Function(_CommitWorktreeRequest) _then) =
      __$CommitWorktreeRequestCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(includeIfNull: false) MergeWorktreeRequest? thenMerge});

  @override
  $MergeWorktreeRequestCopyWith<$Res>? get thenMerge;
}

/// @nodoc
class __$CommitWorktreeRequestCopyWithImpl<$Res> implements _$CommitWorktreeRequestCopyWith<$Res> {
  __$CommitWorktreeRequestCopyWithImpl(this._self, this._then);

  final _CommitWorktreeRequest _self;
  final $Res Function(_CommitWorktreeRequest) _then;

  /// Create a copy of CommitWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? thenMerge = freezed}) {
    return _then(
      _CommitWorktreeRequest(
        thenMerge: freezed == thenMerge
            ? _self.thenMerge
            : thenMerge // ignore: cast_nullable_to_non_nullable
                  as MergeWorktreeRequest?,
      ),
    );
  }

  /// Create a copy of CommitWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $MergeWorktreeRequestCopyWith<$Res>? get thenMerge {
    if (_self.thenMerge == null) {
      return null;
    }

    return $MergeWorktreeRequestCopyWith<$Res>(_self.thenMerge!, (value) {
      return _then(_self.copyWith(thenMerge: value));
    });
  }
}

/// @nodoc
mixin _$WorktreeAgentResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  String? get agentId;
  bool get queued;
  String? get goalId;

  /// Create a copy of WorktreeAgentResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorktreeAgentResultCopyWith<WorktreeAgentResult> get copyWith =>
      _$WorktreeAgentResultCopyWithImpl<WorktreeAgentResult>(this as WorktreeAgentResult, _$identity);

  /// Serializes this WorktreeAgentResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as WorktreeAgentResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorktreeAgentResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.queued, _this.queued) || other.queued == _this.queued) &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as WorktreeAgentResult;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, _this.ok, _this.agentId, _this.queued, _this.goalId);
  }

  @override
  String toString() {
    final _this = this as WorktreeAgentResult;
    return 'WorktreeAgentResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, agentId: ${_this.agentId}, queued: ${_this.queued}, goalId: ${_this.goalId})';
  }
}

/// @nodoc
abstract mixin class $WorktreeAgentResultCopyWith<$Res> {
  factory $WorktreeAgentResultCopyWith(WorktreeAgentResult value, $Res Function(WorktreeAgentResult) _then) =
      _$WorktreeAgentResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String? agentId,
    bool queued,
    String? goalId,
  });
}

/// @nodoc
class _$WorktreeAgentResultCopyWithImpl<$Res> implements $WorktreeAgentResultCopyWith<$Res> {
  _$WorktreeAgentResultCopyWithImpl(this._self, this._then);

  final WorktreeAgentResult _self;
  final $Res Function(WorktreeAgentResult) _then;

  /// Create a copy of WorktreeAgentResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? agentId = freezed,
    Object? queued = null,
    Object? goalId = freezed,
  }) {
    return _then(
      WorktreeAgentResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        queued: null == queued
            ? _self.queued
            : queued // ignore: cast_nullable_to_non_nullable
                  as bool,
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [WorktreeAgentResult].
extension WorktreeAgentResultPatterns on WorktreeAgentResult {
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
    TResult Function(_WorktreeAgentResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeAgentResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_WorktreeAgentResult value) $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeAgentResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_WorktreeAgentResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeAgentResult() when $default != null:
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      String? agentId,
      bool queued,
      String? goalId,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeAgentResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.queued, _that.goalId);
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      String? agentId,
      bool queued,
      String? goalId,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WorktreeAgentResult():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.queued, _that.goalId);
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      String? agentId,
      bool queued,
      String? goalId,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WorktreeAgentResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.queued, _that.goalId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _WorktreeAgentResult implements WorktreeAgentResult {
  const _WorktreeAgentResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    this.agentId,
    required this.queued,
    this.goalId,
  });
  factory _WorktreeAgentResult.fromJson(Map<String, dynamic> json) => _$WorktreeAgentResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final String? agentId;
  @override
  final bool queued;
  @override
  final String? goalId;

  /// Create a copy of WorktreeAgentResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$WorktreeAgentResultCopyWith<_WorktreeAgentResult> get copyWith =>
      __$WorktreeAgentResultCopyWithImpl<_WorktreeAgentResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$WorktreeAgentResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _WorktreeAgentResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.queued, queued) || other.queued == queued) &&
            (identical(other.goalId, goalId) || other.goalId == goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, agentId, queued, goalId);
  }

  @override
  String toString() {
    return 'WorktreeAgentResult(serverTime: $serverTime, seq: $seq, ok: $ok, agentId: $agentId, queued: $queued, goalId: $goalId)';
  }
}

/// @nodoc
abstract mixin class _$WorktreeAgentResultCopyWith<$Res> implements $WorktreeAgentResultCopyWith<$Res> {
  factory _$WorktreeAgentResultCopyWith(_WorktreeAgentResult value, $Res Function(_WorktreeAgentResult) _then) =
      __$WorktreeAgentResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String? agentId,
    bool queued,
    String? goalId,
  });
}

/// @nodoc
class __$WorktreeAgentResultCopyWithImpl<$Res> implements _$WorktreeAgentResultCopyWith<$Res> {
  __$WorktreeAgentResultCopyWithImpl(this._self, this._then);

  final _WorktreeAgentResult _self;
  final $Res Function(_WorktreeAgentResult) _then;

  /// Create a copy of WorktreeAgentResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? agentId = freezed,
    Object? queued = null,
    Object? goalId = freezed,
  }) {
    return _then(
      _WorktreeAgentResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        queued: null == queued
            ? _self.queued
            : queued // ignore: cast_nullable_to_non_nullable
                  as bool,
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$RepoMainRequest {
  @JsonKey(unknownEnumValue: RepoMainAction.unknown)
  RepoMainAction get action;
  @JsonKey(includeIfNull: false)
  bool? get confirm;

  /// Create a copy of RepoMainRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RepoMainRequestCopyWith<RepoMainRequest> get copyWith =>
      _$RepoMainRequestCopyWithImpl<RepoMainRequest>(this as RepoMainRequest, _$identity);

  /// Serializes this RepoMainRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RepoMainRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RepoMainRequest &&
            (identical(other.action, _this.action) || other.action == _this.action) &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RepoMainRequest;
    return Object.hash(runtimeType, _this.action, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as RepoMainRequest;
    return 'RepoMainRequest(action: ${_this.action}, confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $RepoMainRequestCopyWith<$Res> {
  factory $RepoMainRequestCopyWith(RepoMainRequest value, $Res Function(RepoMainRequest) _then) =
      _$RepoMainRequestCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: RepoMainAction.unknown) RepoMainAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class _$RepoMainRequestCopyWithImpl<$Res> implements $RepoMainRequestCopyWith<$Res> {
  _$RepoMainRequestCopyWithImpl(this._self, this._then);

  final RepoMainRequest _self;
  final $Res Function(RepoMainRequest) _then;

  /// Create a copy of RepoMainRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? action = null, Object? confirm = freezed}) {
    return _then(
      RepoMainRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as RepoMainAction,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RepoMainRequest].
extension RepoMainRequestPatterns on RepoMainRequest {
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
    TResult Function(_RepoMainRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RepoMainRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_RepoMainRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _RepoMainRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RepoMainRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _RepoMainRequest() when $default != null:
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
      @JsonKey(unknownEnumValue: RepoMainAction.unknown) RepoMainAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RepoMainRequest() when $default != null:
        return $default(_that.action, _that.confirm);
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
      @JsonKey(unknownEnumValue: RepoMainAction.unknown) RepoMainAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RepoMainRequest():
        return $default(_that.action, _that.confirm);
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
      @JsonKey(unknownEnumValue: RepoMainAction.unknown) RepoMainAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RepoMainRequest() when $default != null:
        return $default(_that.action, _that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RepoMainRequest implements RepoMainRequest {
  const _RepoMainRequest({
    @JsonKey(unknownEnumValue: RepoMainAction.unknown) required this.action,
    @JsonKey(includeIfNull: false) this.confirm,
  });
  factory _RepoMainRequest.fromJson(Map<String, dynamic> json) => _$RepoMainRequestFromJson(json);

  @override
  @JsonKey(unknownEnumValue: RepoMainAction.unknown)
  final RepoMainAction action;
  @override
  @JsonKey(includeIfNull: false)
  final bool? confirm;

  /// Create a copy of RepoMainRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RepoMainRequestCopyWith<_RepoMainRequest> get copyWith =>
      __$RepoMainRequestCopyWithImpl<_RepoMainRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RepoMainRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RepoMainRequest &&
            (identical(other.action, action) || other.action == action) &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, action, confirm);
  }

  @override
  String toString() {
    return 'RepoMainRequest(action: $action, confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$RepoMainRequestCopyWith<$Res> implements $RepoMainRequestCopyWith<$Res> {
  factory _$RepoMainRequestCopyWith(_RepoMainRequest value, $Res Function(_RepoMainRequest) _then) =
      __$RepoMainRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: RepoMainAction.unknown) RepoMainAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class __$RepoMainRequestCopyWithImpl<$Res> implements _$RepoMainRequestCopyWith<$Res> {
  __$RepoMainRequestCopyWithImpl(this._self, this._then);

  final _RepoMainRequest _self;
  final $Res Function(_RepoMainRequest) _then;

  /// Create a copy of RepoMainRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? action = null, Object? confirm = freezed}) {
    return _then(
      _RepoMainRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as RepoMainAction,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$MergeAllRequest {
  bool get confirm;
  @JsonKey(includeIfNull: false)
  bool? get squash;
  @JsonKey(includeIfNull: false)
  bool? get clean;

  /// Create a copy of MergeAllRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $MergeAllRequestCopyWith<MergeAllRequest> get copyWith =>
      _$MergeAllRequestCopyWithImpl<MergeAllRequest>(this as MergeAllRequest, _$identity);

  /// Serializes this MergeAllRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as MergeAllRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is MergeAllRequest &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm) &&
            (identical(other.squash, _this.squash) || other.squash == _this.squash) &&
            (identical(other.clean, _this.clean) || other.clean == _this.clean));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as MergeAllRequest;
    return Object.hash(runtimeType, _this.confirm, _this.squash, _this.clean);
  }

  @override
  String toString() {
    final _this = this as MergeAllRequest;
    return 'MergeAllRequest(confirm: ${_this.confirm}, squash: ${_this.squash}, clean: ${_this.clean})';
  }
}

/// @nodoc
abstract mixin class $MergeAllRequestCopyWith<$Res> {
  factory $MergeAllRequestCopyWith(MergeAllRequest value, $Res Function(MergeAllRequest) _then) =
      _$MergeAllRequestCopyWithImpl;
  @useResult
  $Res call({bool confirm, @JsonKey(includeIfNull: false) bool? squash, @JsonKey(includeIfNull: false) bool? clean});
}

/// @nodoc
class _$MergeAllRequestCopyWithImpl<$Res> implements $MergeAllRequestCopyWith<$Res> {
  _$MergeAllRequestCopyWithImpl(this._self, this._then);

  final MergeAllRequest _self;
  final $Res Function(MergeAllRequest) _then;

  /// Create a copy of MergeAllRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? confirm = null, Object? squash = freezed, Object? clean = freezed}) {
    return _then(
      MergeAllRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
        squash: freezed == squash
            ? _self.squash
            : squash // ignore: cast_nullable_to_non_nullable
                  as bool?,
        clean: freezed == clean
            ? _self.clean
            : clean // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [MergeAllRequest].
extension MergeAllRequestPatterns on MergeAllRequest {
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
    TResult Function(_MergeAllRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeAllRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_MergeAllRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _MergeAllRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_MergeAllRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _MergeAllRequest() when $default != null:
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
      bool confirm,
      @JsonKey(includeIfNull: false) bool? squash,
      @JsonKey(includeIfNull: false) bool? clean,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeAllRequest() when $default != null:
        return $default(_that.confirm, _that.squash, _that.clean);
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
      bool confirm,
      @JsonKey(includeIfNull: false) bool? squash,
      @JsonKey(includeIfNull: false) bool? clean,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeAllRequest():
        return $default(_that.confirm, _that.squash, _that.clean);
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
      bool confirm,
      @JsonKey(includeIfNull: false) bool? squash,
      @JsonKey(includeIfNull: false) bool? clean,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeAllRequest() when $default != null:
        return $default(_that.confirm, _that.squash, _that.clean);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _MergeAllRequest implements MergeAllRequest {
  const _MergeAllRequest({
    this.confirm = true,
    @JsonKey(includeIfNull: false) this.squash,
    @JsonKey(includeIfNull: false) this.clean,
  });
  factory _MergeAllRequest.fromJson(Map<String, dynamic> json) => _$MergeAllRequestFromJson(json);

  @override
  @JsonKey()
  final bool confirm;
  @override
  @JsonKey(includeIfNull: false)
  final bool? squash;
  @override
  @JsonKey(includeIfNull: false)
  final bool? clean;

  /// Create a copy of MergeAllRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$MergeAllRequestCopyWith<_MergeAllRequest> get copyWith =>
      __$MergeAllRequestCopyWithImpl<_MergeAllRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$MergeAllRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _MergeAllRequest &&
            (identical(other.confirm, confirm) || other.confirm == confirm) &&
            (identical(other.squash, squash) || other.squash == squash) &&
            (identical(other.clean, clean) || other.clean == clean));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, confirm, squash, clean);
  }

  @override
  String toString() {
    return 'MergeAllRequest(confirm: $confirm, squash: $squash, clean: $clean)';
  }
}

/// @nodoc
abstract mixin class _$MergeAllRequestCopyWith<$Res> implements $MergeAllRequestCopyWith<$Res> {
  factory _$MergeAllRequestCopyWith(_MergeAllRequest value, $Res Function(_MergeAllRequest) _then) =
      __$MergeAllRequestCopyWithImpl;
  @override
  @useResult
  $Res call({bool confirm, @JsonKey(includeIfNull: false) bool? squash, @JsonKey(includeIfNull: false) bool? clean});
}

/// @nodoc
class __$MergeAllRequestCopyWithImpl<$Res> implements _$MergeAllRequestCopyWith<$Res> {
  __$MergeAllRequestCopyWithImpl(this._self, this._then);

  final _MergeAllRequest _self;
  final $Res Function(_MergeAllRequest) _then;

  /// Create a copy of MergeAllRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? confirm = null, Object? squash = freezed, Object? clean = freezed}) {
    return _then(
      _MergeAllRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
        squash: freezed == squash
            ? _self.squash
            : squash // ignore: cast_nullable_to_non_nullable
                  as bool?,
        clean: freezed == clean
            ? _self.clean
            : clean // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$MergeAllResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  List<MergeAllEntry> get merged;
  List<MergeAllEntry> get queued;
  List<MergeAllEntry> get refused;

  /// Create a copy of MergeAllResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $MergeAllResultCopyWith<MergeAllResult> get copyWith =>
      _$MergeAllResultCopyWithImpl<MergeAllResult>(this as MergeAllResult, _$identity);

  /// Serializes this MergeAllResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as MergeAllResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is MergeAllResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            const DeepCollectionEquality().equals(other.merged, _this.merged) &&
            const DeepCollectionEquality().equals(other.queued, _this.queued) &&
            const DeepCollectionEquality().equals(other.refused, _this.refused));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as MergeAllResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.ok,
      const DeepCollectionEquality().hash(_this.merged),
      const DeepCollectionEquality().hash(_this.queued),
      const DeepCollectionEquality().hash(_this.refused),
    );
  }

  @override
  String toString() {
    final _this = this as MergeAllResult;
    return 'MergeAllResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, merged: ${_this.merged}, queued: ${_this.queued}, refused: ${_this.refused})';
  }
}

/// @nodoc
abstract mixin class $MergeAllResultCopyWith<$Res> {
  factory $MergeAllResultCopyWith(MergeAllResult value, $Res Function(MergeAllResult) _then) =
      _$MergeAllResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    List<MergeAllEntry> merged,
    List<MergeAllEntry> queued,
    List<MergeAllEntry> refused,
  });
}

/// @nodoc
class _$MergeAllResultCopyWithImpl<$Res> implements $MergeAllResultCopyWith<$Res> {
  _$MergeAllResultCopyWithImpl(this._self, this._then);

  final MergeAllResult _self;
  final $Res Function(MergeAllResult) _then;

  /// Create a copy of MergeAllResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? merged = null,
    Object? queued = null,
    Object? refused = null,
  }) {
    return _then(
      MergeAllResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        merged: null == merged
            ? _self.merged
            : merged // ignore: cast_nullable_to_non_nullable
                  as List<MergeAllEntry>,
        queued: null == queued
            ? _self.queued
            : queued // ignore: cast_nullable_to_non_nullable
                  as List<MergeAllEntry>,
        refused: null == refused
            ? _self.refused
            : refused // ignore: cast_nullable_to_non_nullable
                  as List<MergeAllEntry>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [MergeAllResult].
extension MergeAllResultPatterns on MergeAllResult {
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
    TResult Function(_MergeAllResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeAllResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_MergeAllResult value) $default) {
    final _that = this;
    switch (_that) {
      case _MergeAllResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_MergeAllResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _MergeAllResult() when $default != null:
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      List<MergeAllEntry> merged,
      List<MergeAllEntry> queued,
      List<MergeAllEntry> refused,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeAllResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.merged, _that.queued, _that.refused);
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      List<MergeAllEntry> merged,
      List<MergeAllEntry> queued,
      List<MergeAllEntry> refused,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeAllResult():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.merged, _that.queued, _that.refused);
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      List<MergeAllEntry> merged,
      List<MergeAllEntry> queued,
      List<MergeAllEntry> refused,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeAllResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.merged, _that.queued, _that.refused);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _MergeAllResult implements MergeAllResult {
  const _MergeAllResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    List<MergeAllEntry> merged = const <MergeAllEntry>[],
    List<MergeAllEntry> queued = const <MergeAllEntry>[],
    List<MergeAllEntry> refused = const <MergeAllEntry>[],
  }) : _merged = merged,
       _queued = queued,
       _refused = refused;
  factory _MergeAllResult.fromJson(Map<String, dynamic> json) => _$MergeAllResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  final List<MergeAllEntry> _merged;
  @override
  @JsonKey()
  List<MergeAllEntry> get merged {
    if (_merged is EqualUnmodifiableListView) return _merged;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_merged);
  }

  final List<MergeAllEntry> _queued;
  @override
  @JsonKey()
  List<MergeAllEntry> get queued {
    if (_queued is EqualUnmodifiableListView) return _queued;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_queued);
  }

  final List<MergeAllEntry> _refused;
  @override
  @JsonKey()
  List<MergeAllEntry> get refused {
    if (_refused is EqualUnmodifiableListView) return _refused;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_refused);
  }

  /// Create a copy of MergeAllResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$MergeAllResultCopyWith<_MergeAllResult> get copyWith =>
      __$MergeAllResultCopyWithImpl<_MergeAllResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$MergeAllResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _MergeAllResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            const DeepCollectionEquality().equals(other.merged, _merged) &&
            const DeepCollectionEquality().equals(other.queued, _queued) &&
            const DeepCollectionEquality().equals(other.refused, _refused));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      ok,
      const DeepCollectionEquality().hash(_merged),
      const DeepCollectionEquality().hash(_queued),
      const DeepCollectionEquality().hash(_refused),
    );
  }

  @override
  String toString() {
    return 'MergeAllResult(serverTime: $serverTime, seq: $seq, ok: $ok, merged: $merged, queued: $queued, refused: $refused)';
  }
}

/// @nodoc
abstract mixin class _$MergeAllResultCopyWith<$Res> implements $MergeAllResultCopyWith<$Res> {
  factory _$MergeAllResultCopyWith(_MergeAllResult value, $Res Function(_MergeAllResult) _then) =
      __$MergeAllResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    List<MergeAllEntry> merged,
    List<MergeAllEntry> queued,
    List<MergeAllEntry> refused,
  });
}

/// @nodoc
class __$MergeAllResultCopyWithImpl<$Res> implements _$MergeAllResultCopyWith<$Res> {
  __$MergeAllResultCopyWithImpl(this._self, this._then);

  final _MergeAllResult _self;
  final $Res Function(_MergeAllResult) _then;

  /// Create a copy of MergeAllResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? merged = null,
    Object? queued = null,
    Object? refused = null,
  }) {
    return _then(
      _MergeAllResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        merged: null == merged
            ? _self._merged
            : merged // ignore: cast_nullable_to_non_nullable
                  as List<MergeAllEntry>,
        queued: null == queued
            ? _self._queued
            : queued // ignore: cast_nullable_to_non_nullable
                  as List<MergeAllEntry>,
        refused: null == refused
            ? _self._refused
            : refused // ignore: cast_nullable_to_non_nullable
                  as List<MergeAllEntry>,
      ),
    );
  }
}

/// @nodoc
mixin _$MergeAllEntry {
  String get worktreeId;
  String get branch;

  /// Null when merged.
  @JsonKey(unknownEnumValue: MergeAllReason.unknown)
  MergeAllReason? get reason;

  /// The box's words, when it has more to say.
  String? get message;

  /// Create a copy of MergeAllEntry
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $MergeAllEntryCopyWith<MergeAllEntry> get copyWith =>
      _$MergeAllEntryCopyWithImpl<MergeAllEntry>(this as MergeAllEntry, _$identity);

  /// Serializes this MergeAllEntry to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as MergeAllEntry;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is MergeAllEntry &&
            (identical(other.worktreeId, _this.worktreeId) || other.worktreeId == _this.worktreeId) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.reason, _this.reason) || other.reason == _this.reason) &&
            (identical(other.message, _this.message) || other.message == _this.message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as MergeAllEntry;
    return Object.hash(runtimeType, _this.worktreeId, _this.branch, _this.reason, _this.message);
  }

  @override
  String toString() {
    final _this = this as MergeAllEntry;
    return 'MergeAllEntry(worktreeId: ${_this.worktreeId}, branch: ${_this.branch}, reason: ${_this.reason}, message: ${_this.message})';
  }
}

/// @nodoc
abstract mixin class $MergeAllEntryCopyWith<$Res> {
  factory $MergeAllEntryCopyWith(MergeAllEntry value, $Res Function(MergeAllEntry) _then) = _$MergeAllEntryCopyWithImpl;
  @useResult
  $Res call({
    String worktreeId,
    String branch,
    @JsonKey(unknownEnumValue: MergeAllReason.unknown) MergeAllReason? reason,
    String? message,
  });
}

/// @nodoc
class _$MergeAllEntryCopyWithImpl<$Res> implements $MergeAllEntryCopyWith<$Res> {
  _$MergeAllEntryCopyWithImpl(this._self, this._then);

  final MergeAllEntry _self;
  final $Res Function(MergeAllEntry) _then;

  /// Create a copy of MergeAllEntry
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? worktreeId = null, Object? branch = null, Object? reason = freezed, Object? message = freezed}) {
    return _then(
      MergeAllEntry(
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        reason: freezed == reason
            ? _self.reason
            : reason // ignore: cast_nullable_to_non_nullable
                  as MergeAllReason?,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [MergeAllEntry].
extension MergeAllEntryPatterns on MergeAllEntry {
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
    TResult Function(_MergeAllEntry value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeAllEntry() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_MergeAllEntry value) $default) {
    final _that = this;
    switch (_that) {
      case _MergeAllEntry():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_MergeAllEntry value)? $default) {
    final _that = this;
    switch (_that) {
      case _MergeAllEntry() when $default != null:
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
      String branch,
      @JsonKey(unknownEnumValue: MergeAllReason.unknown) MergeAllReason? reason,
      String? message,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeAllEntry() when $default != null:
        return $default(_that.worktreeId, _that.branch, _that.reason, _that.message);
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
      String branch,
      @JsonKey(unknownEnumValue: MergeAllReason.unknown) MergeAllReason? reason,
      String? message,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeAllEntry():
        return $default(_that.worktreeId, _that.branch, _that.reason, _that.message);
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
      String branch,
      @JsonKey(unknownEnumValue: MergeAllReason.unknown) MergeAllReason? reason,
      String? message,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeAllEntry() when $default != null:
        return $default(_that.worktreeId, _that.branch, _that.reason, _that.message);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _MergeAllEntry implements MergeAllEntry {
  const _MergeAllEntry({
    required this.worktreeId,
    required this.branch,
    @JsonKey(unknownEnumValue: MergeAllReason.unknown) this.reason,
    this.message,
  });
  factory _MergeAllEntry.fromJson(Map<String, dynamic> json) => _$MergeAllEntryFromJson(json);

  @override
  final String worktreeId;
  @override
  final String branch;

  /// Null when merged.
  @override
  @JsonKey(unknownEnumValue: MergeAllReason.unknown)
  final MergeAllReason? reason;

  /// The box's words, when it has more to say.
  @override
  final String? message;

  /// Create a copy of MergeAllEntry
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$MergeAllEntryCopyWith<_MergeAllEntry> get copyWith =>
      __$MergeAllEntryCopyWithImpl<_MergeAllEntry>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$MergeAllEntryToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _MergeAllEntry &&
            (identical(other.worktreeId, worktreeId) || other.worktreeId == worktreeId) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.reason, reason) || other.reason == reason) &&
            (identical(other.message, message) || other.message == message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, worktreeId, branch, reason, message);
  }

  @override
  String toString() {
    return 'MergeAllEntry(worktreeId: $worktreeId, branch: $branch, reason: $reason, message: $message)';
  }
}

/// @nodoc
abstract mixin class _$MergeAllEntryCopyWith<$Res> implements $MergeAllEntryCopyWith<$Res> {
  factory _$MergeAllEntryCopyWith(_MergeAllEntry value, $Res Function(_MergeAllEntry) _then) =
      __$MergeAllEntryCopyWithImpl;
  @override
  @useResult
  $Res call({
    String worktreeId,
    String branch,
    @JsonKey(unknownEnumValue: MergeAllReason.unknown) MergeAllReason? reason,
    String? message,
  });
}

/// @nodoc
class __$MergeAllEntryCopyWithImpl<$Res> implements _$MergeAllEntryCopyWith<$Res> {
  __$MergeAllEntryCopyWithImpl(this._self, this._then);

  final _MergeAllEntry _self;
  final $Res Function(_MergeAllEntry) _then;

  /// Create a copy of MergeAllEntry
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? worktreeId = null, Object? branch = null, Object? reason = freezed, Object? message = freezed}) {
    return _then(
      _MergeAllEntry(
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        reason: freezed == reason
            ? _self.reason
            : reason // ignore: cast_nullable_to_non_nullable
                  as MergeAllReason?,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}
