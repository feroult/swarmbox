// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'auth.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PairOffer {
  int get v;
  String get boxId;
  String get name;
  List<String> get urls;
  String get code;
  @TimestampConverter()
  DateTime get expiresAt;

  /// Create a copy of PairOffer
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PairOfferCopyWith<PairOffer> get copyWith => _$PairOfferCopyWithImpl<PairOffer>(this as PairOffer, _$identity);

  /// Serializes this PairOffer to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PairOffer;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PairOffer &&
            (identical(other.v, _this.v) || other.v == _this.v) &&
            (identical(other.boxId, _this.boxId) || other.boxId == _this.boxId) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            const DeepCollectionEquality().equals(other.urls, _this.urls) &&
            (identical(other.code, _this.code) || other.code == _this.code) &&
            (identical(other.expiresAt, _this.expiresAt) || other.expiresAt == _this.expiresAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PairOffer;
    return Object.hash(
      runtimeType,
      _this.v,
      _this.boxId,
      _this.name,
      const DeepCollectionEquality().hash(_this.urls),
      _this.code,
      _this.expiresAt,
    );
  }

  @override
  String toString() {
    final _this = this as PairOffer;
    return 'PairOffer(v: ${_this.v}, boxId: ${_this.boxId}, name: ${_this.name}, urls: ${_this.urls}, code: ${_this.code}, expiresAt: ${_this.expiresAt})';
  }
}

/// @nodoc
abstract mixin class $PairOfferCopyWith<$Res> {
  factory $PairOfferCopyWith(PairOffer value, $Res Function(PairOffer) _then) = _$PairOfferCopyWithImpl;
  @useResult
  $Res call({
    int v,
    String boxId,
    String name,
    List<String> urls,
    String code,
    @TimestampConverter() DateTime expiresAt,
  });
}

/// @nodoc
class _$PairOfferCopyWithImpl<$Res> implements $PairOfferCopyWith<$Res> {
  _$PairOfferCopyWithImpl(this._self, this._then);

  final PairOffer _self;
  final $Res Function(PairOffer) _then;

  /// Create a copy of PairOffer
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? v = null,
    Object? boxId = null,
    Object? name = null,
    Object? urls = null,
    Object? code = null,
    Object? expiresAt = null,
  }) {
    return _then(
      PairOffer(
        v: null == v
            ? _self.v
            : v // ignore: cast_nullable_to_non_nullable
                  as int,
        boxId: null == boxId
            ? _self.boxId
            : boxId // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        urls: null == urls
            ? _self.urls
            : urls // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        code: null == code
            ? _self.code
            : code // ignore: cast_nullable_to_non_nullable
                  as String,
        expiresAt: null == expiresAt
            ? _self.expiresAt
            : expiresAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PairOffer].
extension PairOfferPatterns on PairOffer {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_PairOffer value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _PairOffer() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PairOffer value) $default) {
    final _that = this;
    switch (_that) {
      case _PairOffer():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PairOffer value)? $default) {
    final _that = this;
    switch (_that) {
      case _PairOffer() when $default != null:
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
      int v,
      String boxId,
      String name,
      List<String> urls,
      String code,
      @TimestampConverter() DateTime expiresAt,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PairOffer() when $default != null:
        return $default(_that.v, _that.boxId, _that.name, _that.urls, _that.code, _that.expiresAt);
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
      int v,
      String boxId,
      String name,
      List<String> urls,
      String code,
      @TimestampConverter() DateTime expiresAt,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PairOffer():
        return $default(_that.v, _that.boxId, _that.name, _that.urls, _that.code, _that.expiresAt);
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
      int v,
      String boxId,
      String name,
      List<String> urls,
      String code,
      @TimestampConverter() DateTime expiresAt,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PairOffer() when $default != null:
        return $default(_that.v, _that.boxId, _that.name, _that.urls, _that.code, _that.expiresAt);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PairOffer implements PairOffer {
  const _PairOffer({
    this.v = 1,
    required this.boxId,
    required this.name,
    required List<String> urls,
    required this.code,
    @TimestampConverter() required this.expiresAt,
  }) : _urls = urls;
  factory _PairOffer.fromJson(Map<String, dynamic> json) => _$PairOfferFromJson(json);

  @override
  @JsonKey()
  final int v;
  @override
  final String boxId;
  @override
  final String name;
  final List<String> _urls;
  @override
  List<String> get urls {
    if (_urls is EqualUnmodifiableListView) return _urls;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_urls);
  }

  @override
  final String code;
  @override
  @TimestampConverter()
  final DateTime expiresAt;

  /// Create a copy of PairOffer
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PairOfferCopyWith<_PairOffer> get copyWith => __$PairOfferCopyWithImpl<_PairOffer>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PairOfferToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PairOffer &&
            (identical(other.v, v) || other.v == v) &&
            (identical(other.boxId, boxId) || other.boxId == boxId) &&
            (identical(other.name, name) || other.name == name) &&
            const DeepCollectionEquality().equals(other.urls, _urls) &&
            (identical(other.code, code) || other.code == code) &&
            (identical(other.expiresAt, expiresAt) || other.expiresAt == expiresAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, v, boxId, name, const DeepCollectionEquality().hash(_urls), code, expiresAt);
  }

  @override
  String toString() {
    return 'PairOffer(v: $v, boxId: $boxId, name: $name, urls: $urls, code: $code, expiresAt: $expiresAt)';
  }
}

/// @nodoc
abstract mixin class _$PairOfferCopyWith<$Res> implements $PairOfferCopyWith<$Res> {
  factory _$PairOfferCopyWith(_PairOffer value, $Res Function(_PairOffer) _then) = __$PairOfferCopyWithImpl;
  @override
  @useResult
  $Res call({
    int v,
    String boxId,
    String name,
    List<String> urls,
    String code,
    @TimestampConverter() DateTime expiresAt,
  });
}

/// @nodoc
class __$PairOfferCopyWithImpl<$Res> implements _$PairOfferCopyWith<$Res> {
  __$PairOfferCopyWithImpl(this._self, this._then);

  final _PairOffer _self;
  final $Res Function(_PairOffer) _then;

  /// Create a copy of PairOffer
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? v = null,
    Object? boxId = null,
    Object? name = null,
    Object? urls = null,
    Object? code = null,
    Object? expiresAt = null,
  }) {
    return _then(
      _PairOffer(
        v: null == v
            ? _self.v
            : v // ignore: cast_nullable_to_non_nullable
                  as int,
        boxId: null == boxId
            ? _self.boxId
            : boxId // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        urls: null == urls
            ? _self._urls
            : urls // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        code: null == code
            ? _self.code
            : code // ignore: cast_nullable_to_non_nullable
                  as String,
        expiresAt: null == expiresAt
            ? _self.expiresAt
            : expiresAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// @nodoc
mixin _$PairRequest {
  @JsonKey(includeIfNull: false)
  String? get code;
  String get devicePublicKey;
  String get deviceName;
  String get platform;

  /// Create a copy of PairRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PairRequestCopyWith<PairRequest> get copyWith =>
      _$PairRequestCopyWithImpl<PairRequest>(this as PairRequest, _$identity);

  /// Serializes this PairRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PairRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PairRequest &&
            (identical(other.code, _this.code) || other.code == _this.code) &&
            (identical(other.devicePublicKey, _this.devicePublicKey) ||
                other.devicePublicKey == _this.devicePublicKey) &&
            (identical(other.deviceName, _this.deviceName) || other.deviceName == _this.deviceName) &&
            (identical(other.platform, _this.platform) || other.platform == _this.platform));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PairRequest;
    return Object.hash(runtimeType, _this.code, _this.devicePublicKey, _this.deviceName, _this.platform);
  }

  @override
  String toString() {
    final _this = this as PairRequest;
    return 'PairRequest(code: ${_this.code}, devicePublicKey: ${_this.devicePublicKey}, deviceName: ${_this.deviceName}, platform: ${_this.platform})';
  }
}

/// @nodoc
abstract mixin class $PairRequestCopyWith<$Res> {
  factory $PairRequestCopyWith(PairRequest value, $Res Function(PairRequest) _then) = _$PairRequestCopyWithImpl;
  @useResult
  $Res call({@JsonKey(includeIfNull: false) String? code, String devicePublicKey, String deviceName, String platform});
}

/// @nodoc
class _$PairRequestCopyWithImpl<$Res> implements $PairRequestCopyWith<$Res> {
  _$PairRequestCopyWithImpl(this._self, this._then);

  final PairRequest _self;
  final $Res Function(PairRequest) _then;

  /// Create a copy of PairRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? code = freezed,
    Object? devicePublicKey = null,
    Object? deviceName = null,
    Object? platform = null,
  }) {
    return _then(
      PairRequest(
        code: freezed == code
            ? _self.code
            : code // ignore: cast_nullable_to_non_nullable
                  as String?,
        devicePublicKey: null == devicePublicKey
            ? _self.devicePublicKey
            : devicePublicKey // ignore: cast_nullable_to_non_nullable
                  as String,
        deviceName: null == deviceName
            ? _self.deviceName
            : deviceName // ignore: cast_nullable_to_non_nullable
                  as String,
        platform: null == platform
            ? _self.platform
            : platform // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PairRequest].
extension PairRequestPatterns on PairRequest {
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
    TResult Function(_PairRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PairRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PairRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _PairRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PairRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _PairRequest() when $default != null:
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
      @JsonKey(includeIfNull: false) String? code,
      String devicePublicKey,
      String deviceName,
      String platform,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PairRequest() when $default != null:
        return $default(_that.code, _that.devicePublicKey, _that.deviceName, _that.platform);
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
      @JsonKey(includeIfNull: false) String? code,
      String devicePublicKey,
      String deviceName,
      String platform,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PairRequest():
        return $default(_that.code, _that.devicePublicKey, _that.deviceName, _that.platform);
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
      @JsonKey(includeIfNull: false) String? code,
      String devicePublicKey,
      String deviceName,
      String platform,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PairRequest() when $default != null:
        return $default(_that.code, _that.devicePublicKey, _that.deviceName, _that.platform);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PairRequest implements PairRequest {
  const _PairRequest({
    @JsonKey(includeIfNull: false) this.code,
    required this.devicePublicKey,
    required this.deviceName,
    required this.platform,
  });
  factory _PairRequest.fromJson(Map<String, dynamic> json) => _$PairRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final String? code;
  @override
  final String devicePublicKey;
  @override
  final String deviceName;
  @override
  final String platform;

  /// Create a copy of PairRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PairRequestCopyWith<_PairRequest> get copyWith => __$PairRequestCopyWithImpl<_PairRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PairRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PairRequest &&
            (identical(other.code, code) || other.code == code) &&
            (identical(other.devicePublicKey, devicePublicKey) || other.devicePublicKey == devicePublicKey) &&
            (identical(other.deviceName, deviceName) || other.deviceName == deviceName) &&
            (identical(other.platform, platform) || other.platform == platform));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, code, devicePublicKey, deviceName, platform);
  }

  @override
  String toString() {
    return 'PairRequest(code: $code, devicePublicKey: $devicePublicKey, deviceName: $deviceName, platform: $platform)';
  }
}

/// @nodoc
abstract mixin class _$PairRequestCopyWith<$Res> implements $PairRequestCopyWith<$Res> {
  factory _$PairRequestCopyWith(_PairRequest value, $Res Function(_PairRequest) _then) = __$PairRequestCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(includeIfNull: false) String? code, String devicePublicKey, String deviceName, String platform});
}

/// @nodoc
class __$PairRequestCopyWithImpl<$Res> implements _$PairRequestCopyWith<$Res> {
  __$PairRequestCopyWithImpl(this._self, this._then);

  final _PairRequest _self;
  final $Res Function(_PairRequest) _then;

  /// Create a copy of PairRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? code = freezed,
    Object? devicePublicKey = null,
    Object? deviceName = null,
    Object? platform = null,
  }) {
    return _then(
      _PairRequest(
        code: freezed == code
            ? _self.code
            : code // ignore: cast_nullable_to_non_nullable
                  as String?,
        devicePublicKey: null == devicePublicKey
            ? _self.devicePublicKey
            : devicePublicKey // ignore: cast_nullable_to_non_nullable
                  as String,
        deviceName: null == deviceName
            ? _self.deviceName
            : deviceName // ignore: cast_nullable_to_non_nullable
                  as String,
        platform: null == platform
            ? _self.platform
            : platform // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$PairResponse {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get deviceId;
  String get boxId;
  List<String> get scopes;

  /// Create a copy of PairResponse
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PairResponseCopyWith<PairResponse> get copyWith =>
      _$PairResponseCopyWithImpl<PairResponse>(this as PairResponse, _$identity);

  /// Serializes this PairResponse to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PairResponse;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PairResponse &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.deviceId, _this.deviceId) || other.deviceId == _this.deviceId) &&
            (identical(other.boxId, _this.boxId) || other.boxId == _this.boxId) &&
            const DeepCollectionEquality().equals(other.scopes, _this.scopes));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PairResponse;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.deviceId,
      _this.boxId,
      const DeepCollectionEquality().hash(_this.scopes),
    );
  }

  @override
  String toString() {
    final _this = this as PairResponse;
    return 'PairResponse(serverTime: ${_this.serverTime}, seq: ${_this.seq}, deviceId: ${_this.deviceId}, boxId: ${_this.boxId}, scopes: ${_this.scopes})';
  }
}

/// @nodoc
abstract mixin class $PairResponseCopyWith<$Res> {
  factory $PairResponseCopyWith(PairResponse value, $Res Function(PairResponse) _then) = _$PairResponseCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String deviceId,
    String boxId,
    List<String> scopes,
  });
}

/// @nodoc
class _$PairResponseCopyWithImpl<$Res> implements $PairResponseCopyWith<$Res> {
  _$PairResponseCopyWithImpl(this._self, this._then);

  final PairResponse _self;
  final $Res Function(PairResponse) _then;

  /// Create a copy of PairResponse
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? deviceId = null,
    Object? boxId = null,
    Object? scopes = null,
  }) {
    return _then(
      PairResponse(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        deviceId: null == deviceId
            ? _self.deviceId
            : deviceId // ignore: cast_nullable_to_non_nullable
                  as String,
        boxId: null == boxId
            ? _self.boxId
            : boxId // ignore: cast_nullable_to_non_nullable
                  as String,
        scopes: null == scopes
            ? _self.scopes
            : scopes // ignore: cast_nullable_to_non_nullable
                  as List<String>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PairResponse].
extension PairResponsePatterns on PairResponse {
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
    TResult Function(_PairResponse value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PairResponse() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PairResponse value) $default) {
    final _that = this;
    switch (_that) {
      case _PairResponse():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PairResponse value)? $default) {
    final _that = this;
    switch (_that) {
      case _PairResponse() when $default != null:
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
      String deviceId,
      String boxId,
      List<String> scopes,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PairResponse() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.deviceId, _that.boxId, _that.scopes);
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
      String deviceId,
      String boxId,
      List<String> scopes,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PairResponse():
        return $default(_that.serverTime, _that.seq, _that.deviceId, _that.boxId, _that.scopes);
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
      String deviceId,
      String boxId,
      List<String> scopes,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PairResponse() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.deviceId, _that.boxId, _that.scopes);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PairResponse implements PairResponse {
  const _PairResponse({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.deviceId,
    required this.boxId,
    List<String> scopes = const <String>[],
  }) : _scopes = scopes;
  factory _PairResponse.fromJson(Map<String, dynamic> json) => _$PairResponseFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String deviceId;
  @override
  final String boxId;
  final List<String> _scopes;
  @override
  @JsonKey()
  List<String> get scopes {
    if (_scopes is EqualUnmodifiableListView) return _scopes;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_scopes);
  }

  /// Create a copy of PairResponse
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PairResponseCopyWith<_PairResponse> get copyWith => __$PairResponseCopyWithImpl<_PairResponse>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PairResponseToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PairResponse &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.deviceId, deviceId) || other.deviceId == deviceId) &&
            (identical(other.boxId, boxId) || other.boxId == boxId) &&
            const DeepCollectionEquality().equals(other.scopes, _scopes));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, deviceId, boxId, const DeepCollectionEquality().hash(_scopes));
  }

  @override
  String toString() {
    return 'PairResponse(serverTime: $serverTime, seq: $seq, deviceId: $deviceId, boxId: $boxId, scopes: $scopes)';
  }
}

/// @nodoc
abstract mixin class _$PairResponseCopyWith<$Res> implements $PairResponseCopyWith<$Res> {
  factory _$PairResponseCopyWith(_PairResponse value, $Res Function(_PairResponse) _then) = __$PairResponseCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String deviceId,
    String boxId,
    List<String> scopes,
  });
}

/// @nodoc
class __$PairResponseCopyWithImpl<$Res> implements _$PairResponseCopyWith<$Res> {
  __$PairResponseCopyWithImpl(this._self, this._then);

  final _PairResponse _self;
  final $Res Function(_PairResponse) _then;

  /// Create a copy of PairResponse
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? deviceId = null,
    Object? boxId = null,
    Object? scopes = null,
  }) {
    return _then(
      _PairResponse(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        deviceId: null == deviceId
            ? _self.deviceId
            : deviceId // ignore: cast_nullable_to_non_nullable
                  as String,
        boxId: null == boxId
            ? _self.boxId
            : boxId // ignore: cast_nullable_to_non_nullable
                  as String,
        scopes: null == scopes
            ? _self._scopes
            : scopes // ignore: cast_nullable_to_non_nullable
                  as List<String>,
      ),
    );
  }
}

/// @nodoc
mixin _$AuthChallengeRequest {
  String get deviceId;

  /// Create a copy of AuthChallengeRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AuthChallengeRequestCopyWith<AuthChallengeRequest> get copyWith =>
      _$AuthChallengeRequestCopyWithImpl<AuthChallengeRequest>(this as AuthChallengeRequest, _$identity);

  /// Serializes this AuthChallengeRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AuthChallengeRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AuthChallengeRequest &&
            (identical(other.deviceId, _this.deviceId) || other.deviceId == _this.deviceId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AuthChallengeRequest;
    return Object.hash(runtimeType, _this.deviceId);
  }

  @override
  String toString() {
    final _this = this as AuthChallengeRequest;
    return 'AuthChallengeRequest(deviceId: ${_this.deviceId})';
  }
}

/// @nodoc
abstract mixin class $AuthChallengeRequestCopyWith<$Res> {
  factory $AuthChallengeRequestCopyWith(AuthChallengeRequest value, $Res Function(AuthChallengeRequest) _then) =
      _$AuthChallengeRequestCopyWithImpl;
  @useResult
  $Res call({String deviceId});
}

/// @nodoc
class _$AuthChallengeRequestCopyWithImpl<$Res> implements $AuthChallengeRequestCopyWith<$Res> {
  _$AuthChallengeRequestCopyWithImpl(this._self, this._then);

  final AuthChallengeRequest _self;
  final $Res Function(AuthChallengeRequest) _then;

  /// Create a copy of AuthChallengeRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? deviceId = null}) {
    return _then(
      AuthChallengeRequest(
        deviceId: null == deviceId
            ? _self.deviceId
            : deviceId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AuthChallengeRequest].
extension AuthChallengeRequestPatterns on AuthChallengeRequest {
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
    TResult Function(_AuthChallengeRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AuthChallengeRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AuthChallengeRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _AuthChallengeRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AuthChallengeRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _AuthChallengeRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String deviceId)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _AuthChallengeRequest() when $default != null:
        return $default(_that.deviceId);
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
  TResult when<TResult extends Object?>(TResult Function(String deviceId) $default) {
    final _that = this;
    switch (_that) {
      case _AuthChallengeRequest():
        return $default(_that.deviceId);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String deviceId)? $default) {
    final _that = this;
    switch (_that) {
      case _AuthChallengeRequest() when $default != null:
        return $default(_that.deviceId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AuthChallengeRequest implements AuthChallengeRequest {
  const _AuthChallengeRequest({required this.deviceId});
  factory _AuthChallengeRequest.fromJson(Map<String, dynamic> json) => _$AuthChallengeRequestFromJson(json);

  @override
  final String deviceId;

  /// Create a copy of AuthChallengeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AuthChallengeRequestCopyWith<_AuthChallengeRequest> get copyWith =>
      __$AuthChallengeRequestCopyWithImpl<_AuthChallengeRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AuthChallengeRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AuthChallengeRequest &&
            (identical(other.deviceId, deviceId) || other.deviceId == deviceId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, deviceId);
  }

  @override
  String toString() {
    return 'AuthChallengeRequest(deviceId: $deviceId)';
  }
}

/// @nodoc
abstract mixin class _$AuthChallengeRequestCopyWith<$Res> implements $AuthChallengeRequestCopyWith<$Res> {
  factory _$AuthChallengeRequestCopyWith(_AuthChallengeRequest value, $Res Function(_AuthChallengeRequest) _then) =
      __$AuthChallengeRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String deviceId});
}

/// @nodoc
class __$AuthChallengeRequestCopyWithImpl<$Res> implements _$AuthChallengeRequestCopyWith<$Res> {
  __$AuthChallengeRequestCopyWithImpl(this._self, this._then);

  final _AuthChallengeRequest _self;
  final $Res Function(_AuthChallengeRequest) _then;

  /// Create a copy of AuthChallengeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? deviceId = null}) {
    return _then(
      _AuthChallengeRequest(
        deviceId: null == deviceId
            ? _self.deviceId
            : deviceId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$AuthChallenge {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get nonce;
  int get expiresIn;

  /// Create a copy of AuthChallenge
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AuthChallengeCopyWith<AuthChallenge> get copyWith =>
      _$AuthChallengeCopyWithImpl<AuthChallenge>(this as AuthChallenge, _$identity);

  /// Serializes this AuthChallenge to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AuthChallenge;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AuthChallenge &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.nonce, _this.nonce) || other.nonce == _this.nonce) &&
            (identical(other.expiresIn, _this.expiresIn) || other.expiresIn == _this.expiresIn));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AuthChallenge;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, _this.nonce, _this.expiresIn);
  }

  @override
  String toString() {
    final _this = this as AuthChallenge;
    return 'AuthChallenge(serverTime: ${_this.serverTime}, seq: ${_this.seq}, nonce: ${_this.nonce}, expiresIn: ${_this.expiresIn})';
  }
}

/// @nodoc
abstract mixin class $AuthChallengeCopyWith<$Res> {
  factory $AuthChallengeCopyWith(AuthChallenge value, $Res Function(AuthChallenge) _then) = _$AuthChallengeCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, String nonce, int expiresIn});
}

/// @nodoc
class _$AuthChallengeCopyWithImpl<$Res> implements $AuthChallengeCopyWith<$Res> {
  _$AuthChallengeCopyWithImpl(this._self, this._then);

  final AuthChallenge _self;
  final $Res Function(AuthChallenge) _then;

  /// Create a copy of AuthChallenge
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? nonce = null, Object? expiresIn = null}) {
    return _then(
      AuthChallenge(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        nonce: null == nonce
            ? _self.nonce
            : nonce // ignore: cast_nullable_to_non_nullable
                  as String,
        expiresIn: null == expiresIn
            ? _self.expiresIn
            : expiresIn // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AuthChallenge].
extension AuthChallengePatterns on AuthChallenge {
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
    TResult Function(_AuthChallenge value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AuthChallenge() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AuthChallenge value) $default) {
    final _that = this;
    switch (_that) {
      case _AuthChallenge():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AuthChallenge value)? $default) {
    final _that = this;
    switch (_that) {
      case _AuthChallenge() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, String nonce, int expiresIn)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AuthChallenge() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.nonce, _that.expiresIn);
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, String nonce, int expiresIn)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AuthChallenge():
        return $default(_that.serverTime, _that.seq, _that.nonce, _that.expiresIn);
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
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, String nonce, int expiresIn)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AuthChallenge() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.nonce, _that.expiresIn);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AuthChallenge extends AuthChallenge {
  const _AuthChallenge({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.nonce,
    required this.expiresIn,
  }) : super._();
  factory _AuthChallenge.fromJson(Map<String, dynamic> json) => _$AuthChallengeFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String nonce;
  @override
  final int expiresIn;

  /// Create a copy of AuthChallenge
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AuthChallengeCopyWith<_AuthChallenge> get copyWith =>
      __$AuthChallengeCopyWithImpl<_AuthChallenge>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AuthChallengeToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AuthChallenge &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.nonce, nonce) || other.nonce == nonce) &&
            (identical(other.expiresIn, expiresIn) || other.expiresIn == expiresIn));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, nonce, expiresIn);
  }

  @override
  String toString() {
    return 'AuthChallenge(serverTime: $serverTime, seq: $seq, nonce: $nonce, expiresIn: $expiresIn)';
  }
}

/// @nodoc
abstract mixin class _$AuthChallengeCopyWith<$Res> implements $AuthChallengeCopyWith<$Res> {
  factory _$AuthChallengeCopyWith(_AuthChallenge value, $Res Function(_AuthChallenge) _then) =
      __$AuthChallengeCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, String nonce, int expiresIn});
}

/// @nodoc
class __$AuthChallengeCopyWithImpl<$Res> implements _$AuthChallengeCopyWith<$Res> {
  __$AuthChallengeCopyWithImpl(this._self, this._then);

  final _AuthChallenge _self;
  final $Res Function(_AuthChallenge) _then;

  /// Create a copy of AuthChallenge
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? nonce = null, Object? expiresIn = null}) {
    return _then(
      _AuthChallenge(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        nonce: null == nonce
            ? _self.nonce
            : nonce // ignore: cast_nullable_to_non_nullable
                  as String,
        expiresIn: null == expiresIn
            ? _self.expiresIn
            : expiresIn // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
mixin _$AuthTokenRequest {
  String get deviceId;
  String get nonce;
  String get signature;

  /// Create a copy of AuthTokenRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AuthTokenRequestCopyWith<AuthTokenRequest> get copyWith =>
      _$AuthTokenRequestCopyWithImpl<AuthTokenRequest>(this as AuthTokenRequest, _$identity);

  /// Serializes this AuthTokenRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AuthTokenRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AuthTokenRequest &&
            (identical(other.deviceId, _this.deviceId) || other.deviceId == _this.deviceId) &&
            (identical(other.nonce, _this.nonce) || other.nonce == _this.nonce) &&
            (identical(other.signature, _this.signature) || other.signature == _this.signature));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AuthTokenRequest;
    return Object.hash(runtimeType, _this.deviceId, _this.nonce, _this.signature);
  }

  @override
  String toString() {
    final _this = this as AuthTokenRequest;
    return 'AuthTokenRequest(deviceId: ${_this.deviceId}, nonce: ${_this.nonce}, signature: ${_this.signature})';
  }
}

/// @nodoc
abstract mixin class $AuthTokenRequestCopyWith<$Res> {
  factory $AuthTokenRequestCopyWith(AuthTokenRequest value, $Res Function(AuthTokenRequest) _then) =
      _$AuthTokenRequestCopyWithImpl;
  @useResult
  $Res call({String deviceId, String nonce, String signature});
}

/// @nodoc
class _$AuthTokenRequestCopyWithImpl<$Res> implements $AuthTokenRequestCopyWith<$Res> {
  _$AuthTokenRequestCopyWithImpl(this._self, this._then);

  final AuthTokenRequest _self;
  final $Res Function(AuthTokenRequest) _then;

  /// Create a copy of AuthTokenRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? deviceId = null, Object? nonce = null, Object? signature = null}) {
    return _then(
      AuthTokenRequest(
        deviceId: null == deviceId
            ? _self.deviceId
            : deviceId // ignore: cast_nullable_to_non_nullable
                  as String,
        nonce: null == nonce
            ? _self.nonce
            : nonce // ignore: cast_nullable_to_non_nullable
                  as String,
        signature: null == signature
            ? _self.signature
            : signature // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AuthTokenRequest].
extension AuthTokenRequestPatterns on AuthTokenRequest {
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
    TResult Function(_AuthTokenRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AuthTokenRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AuthTokenRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _AuthTokenRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AuthTokenRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _AuthTokenRequest() when $default != null:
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
    TResult Function(String deviceId, String nonce, String signature)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AuthTokenRequest() when $default != null:
        return $default(_that.deviceId, _that.nonce, _that.signature);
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
  TResult when<TResult extends Object?>(TResult Function(String deviceId, String nonce, String signature) $default) {
    final _that = this;
    switch (_that) {
      case _AuthTokenRequest():
        return $default(_that.deviceId, _that.nonce, _that.signature);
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
    TResult? Function(String deviceId, String nonce, String signature)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AuthTokenRequest() when $default != null:
        return $default(_that.deviceId, _that.nonce, _that.signature);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AuthTokenRequest implements AuthTokenRequest {
  const _AuthTokenRequest({required this.deviceId, required this.nonce, required this.signature});
  factory _AuthTokenRequest.fromJson(Map<String, dynamic> json) => _$AuthTokenRequestFromJson(json);

  @override
  final String deviceId;
  @override
  final String nonce;
  @override
  final String signature;

  /// Create a copy of AuthTokenRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AuthTokenRequestCopyWith<_AuthTokenRequest> get copyWith =>
      __$AuthTokenRequestCopyWithImpl<_AuthTokenRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AuthTokenRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AuthTokenRequest &&
            (identical(other.deviceId, deviceId) || other.deviceId == deviceId) &&
            (identical(other.nonce, nonce) || other.nonce == nonce) &&
            (identical(other.signature, signature) || other.signature == signature));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, deviceId, nonce, signature);
  }

  @override
  String toString() {
    return 'AuthTokenRequest(deviceId: $deviceId, nonce: $nonce, signature: $signature)';
  }
}

/// @nodoc
abstract mixin class _$AuthTokenRequestCopyWith<$Res> implements $AuthTokenRequestCopyWith<$Res> {
  factory _$AuthTokenRequestCopyWith(_AuthTokenRequest value, $Res Function(_AuthTokenRequest) _then) =
      __$AuthTokenRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String deviceId, String nonce, String signature});
}

/// @nodoc
class __$AuthTokenRequestCopyWithImpl<$Res> implements _$AuthTokenRequestCopyWith<$Res> {
  __$AuthTokenRequestCopyWithImpl(this._self, this._then);

  final _AuthTokenRequest _self;
  final $Res Function(_AuthTokenRequest) _then;

  /// Create a copy of AuthTokenRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? deviceId = null, Object? nonce = null, Object? signature = null}) {
    return _then(
      _AuthTokenRequest(
        deviceId: null == deviceId
            ? _self.deviceId
            : deviceId // ignore: cast_nullable_to_non_nullable
                  as String,
        nonce: null == nonce
            ? _self.nonce
            : nonce // ignore: cast_nullable_to_non_nullable
                  as String,
        signature: null == signature
            ? _self.signature
            : signature // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$AuthToken {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get accessToken;
  int get expiresIn;
  List<String> get scopes;

  /// Create a copy of AuthToken
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AuthTokenCopyWith<AuthToken> get copyWith => _$AuthTokenCopyWithImpl<AuthToken>(this as AuthToken, _$identity);

  /// Serializes this AuthToken to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AuthToken;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AuthToken &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.accessToken, _this.accessToken) || other.accessToken == _this.accessToken) &&
            (identical(other.expiresIn, _this.expiresIn) || other.expiresIn == _this.expiresIn) &&
            const DeepCollectionEquality().equals(other.scopes, _this.scopes));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AuthToken;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.accessToken,
      _this.expiresIn,
      const DeepCollectionEquality().hash(_this.scopes),
    );
  }

  @override
  String toString() {
    final _this = this as AuthToken;
    return 'AuthToken(serverTime: ${_this.serverTime}, seq: ${_this.seq}, accessToken: ${_this.accessToken}, expiresIn: ${_this.expiresIn}, scopes: ${_this.scopes})';
  }
}

/// @nodoc
abstract mixin class $AuthTokenCopyWith<$Res> {
  factory $AuthTokenCopyWith(AuthToken value, $Res Function(AuthToken) _then) = _$AuthTokenCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String accessToken,
    int expiresIn,
    List<String> scopes,
  });
}

/// @nodoc
class _$AuthTokenCopyWithImpl<$Res> implements $AuthTokenCopyWith<$Res> {
  _$AuthTokenCopyWithImpl(this._self, this._then);

  final AuthToken _self;
  final $Res Function(AuthToken) _then;

  /// Create a copy of AuthToken
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? accessToken = null,
    Object? expiresIn = null,
    Object? scopes = null,
  }) {
    return _then(
      AuthToken(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        accessToken: null == accessToken
            ? _self.accessToken
            : accessToken // ignore: cast_nullable_to_non_nullable
                  as String,
        expiresIn: null == expiresIn
            ? _self.expiresIn
            : expiresIn // ignore: cast_nullable_to_non_nullable
                  as int,
        scopes: null == scopes
            ? _self.scopes
            : scopes // ignore: cast_nullable_to_non_nullable
                  as List<String>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AuthToken].
extension AuthTokenPatterns on AuthToken {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_AuthToken value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _AuthToken() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AuthToken value) $default) {
    final _that = this;
    switch (_that) {
      case _AuthToken():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AuthToken value)? $default) {
    final _that = this;
    switch (_that) {
      case _AuthToken() when $default != null:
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
      String accessToken,
      int expiresIn,
      List<String> scopes,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AuthToken() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.accessToken, _that.expiresIn, _that.scopes);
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
      String accessToken,
      int expiresIn,
      List<String> scopes,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AuthToken():
        return $default(_that.serverTime, _that.seq, _that.accessToken, _that.expiresIn, _that.scopes);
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
      String accessToken,
      int expiresIn,
      List<String> scopes,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AuthToken() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.accessToken, _that.expiresIn, _that.scopes);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AuthToken implements AuthToken {
  const _AuthToken({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.accessToken,
    required this.expiresIn,
    List<String> scopes = const <String>[],
  }) : _scopes = scopes;
  factory _AuthToken.fromJson(Map<String, dynamic> json) => _$AuthTokenFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String accessToken;
  @override
  final int expiresIn;
  final List<String> _scopes;
  @override
  @JsonKey()
  List<String> get scopes {
    if (_scopes is EqualUnmodifiableListView) return _scopes;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_scopes);
  }

  /// Create a copy of AuthToken
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AuthTokenCopyWith<_AuthToken> get copyWith => __$AuthTokenCopyWithImpl<_AuthToken>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AuthTokenToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AuthToken &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.accessToken, accessToken) || other.accessToken == accessToken) &&
            (identical(other.expiresIn, expiresIn) || other.expiresIn == expiresIn) &&
            const DeepCollectionEquality().equals(other.scopes, _scopes));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      accessToken,
      expiresIn,
      const DeepCollectionEquality().hash(_scopes),
    );
  }

  @override
  String toString() {
    return 'AuthToken(serverTime: $serverTime, seq: $seq, accessToken: $accessToken, expiresIn: $expiresIn, scopes: $scopes)';
  }
}

/// @nodoc
abstract mixin class _$AuthTokenCopyWith<$Res> implements $AuthTokenCopyWith<$Res> {
  factory _$AuthTokenCopyWith(_AuthToken value, $Res Function(_AuthToken) _then) = __$AuthTokenCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String accessToken,
    int expiresIn,
    List<String> scopes,
  });
}

/// @nodoc
class __$AuthTokenCopyWithImpl<$Res> implements _$AuthTokenCopyWith<$Res> {
  __$AuthTokenCopyWithImpl(this._self, this._then);

  final _AuthToken _self;
  final $Res Function(_AuthToken) _then;

  /// Create a copy of AuthToken
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? accessToken = null,
    Object? expiresIn = null,
    Object? scopes = null,
  }) {
    return _then(
      _AuthToken(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        accessToken: null == accessToken
            ? _self.accessToken
            : accessToken // ignore: cast_nullable_to_non_nullable
                  as String,
        expiresIn: null == expiresIn
            ? _self.expiresIn
            : expiresIn // ignore: cast_nullable_to_non_nullable
                  as int,
        scopes: null == scopes
            ? _self._scopes
            : scopes // ignore: cast_nullable_to_non_nullable
                  as List<String>,
      ),
    );
  }
}
