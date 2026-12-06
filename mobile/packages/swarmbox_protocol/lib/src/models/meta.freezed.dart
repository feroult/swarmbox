// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'meta.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$BoxMeta {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;

  /// `major.minor` of the API the box serves; the major is the path's.
  String get apiVersion;
  String get boxVersion;
  String get boxId;

  /// SWARMBOX_NAME: what the screens call the box.
  String get name;
  String get epoch;
  @SeqConverter()
  Seq get headSeq;

  /// Kept as text: a capability of a newer box is still a capability.
  Set<String> get capabilities;
  String get minAppVersion;

  /// Absent when the box has no sysop.
  @JsonKey(includeIfNull: false)
  MetaSysop? get sysop;

  /// The Studio's language (1.9), the default of the app's System choice; absent from an older box.
  @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown)
  UiLanguage? get uiLanguage;

  /// The Studio's and the cockpit's theme family (1.12), what "Same as the box" shows; absent from an older box.
  @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown)
  BoxTheme? get theme;

  /// Absent when nothing is deprecated.
  @JsonKey(includeIfNull: false)
  List<Deprecation>? get deprecations;

  /// Create a copy of BoxMeta
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxMetaCopyWith<BoxMeta> get copyWith => _$BoxMetaCopyWithImpl<BoxMeta>(this as BoxMeta, _$identity);

  /// Serializes this BoxMeta to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BoxMeta;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxMeta &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.apiVersion, _this.apiVersion) || other.apiVersion == _this.apiVersion) &&
            (identical(other.boxVersion, _this.boxVersion) || other.boxVersion == _this.boxVersion) &&
            (identical(other.boxId, _this.boxId) || other.boxId == _this.boxId) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.epoch, _this.epoch) || other.epoch == _this.epoch) &&
            (identical(other.headSeq, _this.headSeq) || other.headSeq == _this.headSeq) &&
            const DeepCollectionEquality().equals(other.capabilities, _this.capabilities) &&
            (identical(other.minAppVersion, _this.minAppVersion) || other.minAppVersion == _this.minAppVersion) &&
            (identical(other.sysop, _this.sysop) || other.sysop == _this.sysop) &&
            (identical(other.uiLanguage, _this.uiLanguage) || other.uiLanguage == _this.uiLanguage) &&
            (identical(other.theme, _this.theme) || other.theme == _this.theme) &&
            const DeepCollectionEquality().equals(other.deprecations, _this.deprecations));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BoxMeta;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.apiVersion,
      _this.boxVersion,
      _this.boxId,
      _this.name,
      _this.epoch,
      _this.headSeq,
      const DeepCollectionEquality().hash(_this.capabilities),
      _this.minAppVersion,
      _this.sysop,
      _this.uiLanguage,
      _this.theme,
      const DeepCollectionEquality().hash(_this.deprecations),
    );
  }

  @override
  String toString() {
    final _this = this as BoxMeta;
    return 'BoxMeta(serverTime: ${_this.serverTime}, seq: ${_this.seq}, apiVersion: ${_this.apiVersion}, boxVersion: ${_this.boxVersion}, boxId: ${_this.boxId}, name: ${_this.name}, epoch: ${_this.epoch}, headSeq: ${_this.headSeq}, capabilities: ${_this.capabilities}, minAppVersion: ${_this.minAppVersion}, sysop: ${_this.sysop}, uiLanguage: ${_this.uiLanguage}, theme: ${_this.theme}, deprecations: ${_this.deprecations})';
  }
}

/// @nodoc
abstract mixin class $BoxMetaCopyWith<$Res> {
  factory $BoxMetaCopyWith(BoxMeta value, $Res Function(BoxMeta) _then) = _$BoxMetaCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String apiVersion,
    String boxVersion,
    String boxId,
    String name,
    String epoch,
    @SeqConverter() Seq headSeq,
    Set<String> capabilities,
    String minAppVersion,
    @JsonKey(includeIfNull: false) MetaSysop? sysop,
    @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown) UiLanguage? uiLanguage,
    @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown) BoxTheme? theme,
    @JsonKey(includeIfNull: false) List<Deprecation>? deprecations,
  });

  $MetaSysopCopyWith<$Res>? get sysop;
}

/// @nodoc
class _$BoxMetaCopyWithImpl<$Res> implements $BoxMetaCopyWith<$Res> {
  _$BoxMetaCopyWithImpl(this._self, this._then);

  final BoxMeta _self;
  final $Res Function(BoxMeta) _then;

  /// Create a copy of BoxMeta
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? apiVersion = null,
    Object? boxVersion = null,
    Object? boxId = null,
    Object? name = null,
    Object? epoch = null,
    Object? headSeq = null,
    Object? capabilities = null,
    Object? minAppVersion = null,
    Object? sysop = freezed,
    Object? uiLanguage = freezed,
    Object? theme = freezed,
    Object? deprecations = freezed,
  }) {
    return _then(
      BoxMeta(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        apiVersion: null == apiVersion
            ? _self.apiVersion
            : apiVersion // ignore: cast_nullable_to_non_nullable
                  as String,
        boxVersion: null == boxVersion
            ? _self.boxVersion
            : boxVersion // ignore: cast_nullable_to_non_nullable
                  as String,
        boxId: null == boxId
            ? _self.boxId
            : boxId // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        epoch: null == epoch
            ? _self.epoch
            : epoch // ignore: cast_nullable_to_non_nullable
                  as String,
        headSeq: null == headSeq
            ? _self.headSeq
            : headSeq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        capabilities: null == capabilities
            ? _self.capabilities
            : capabilities // ignore: cast_nullable_to_non_nullable
                  as Set<String>,
        minAppVersion: null == minAppVersion
            ? _self.minAppVersion
            : minAppVersion // ignore: cast_nullable_to_non_nullable
                  as String,
        sysop: freezed == sysop
            ? _self.sysop
            : sysop // ignore: cast_nullable_to_non_nullable
                  as MetaSysop?,
        uiLanguage: freezed == uiLanguage
            ? _self.uiLanguage
            : uiLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage?,
        theme: freezed == theme
            ? _self.theme
            : theme // ignore: cast_nullable_to_non_nullable
                  as BoxTheme?,
        deprecations: freezed == deprecations
            ? _self.deprecations
            : deprecations // ignore: cast_nullable_to_non_nullable
                  as List<Deprecation>?,
      ),
    );
  }

  /// Create a copy of BoxMeta
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $MetaSysopCopyWith<$Res>? get sysop {
    if (_self.sysop == null) {
      return null;
    }

    return $MetaSysopCopyWith<$Res>(_self.sysop!, (value) {
      return _then(_self.copyWith(sysop: value));
    });
  }
}

/// Adds pattern-matching-related methods to [BoxMeta].
extension BoxMetaPatterns on BoxMeta {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_BoxMeta value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _BoxMeta() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BoxMeta value) $default) {
    final _that = this;
    switch (_that) {
      case _BoxMeta():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BoxMeta value)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxMeta() when $default != null:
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
      String apiVersion,
      String boxVersion,
      String boxId,
      String name,
      String epoch,
      @SeqConverter() Seq headSeq,
      Set<String> capabilities,
      String minAppVersion,
      @JsonKey(includeIfNull: false) MetaSysop? sysop,
      @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown) UiLanguage? uiLanguage,
      @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown) BoxTheme? theme,
      @JsonKey(includeIfNull: false) List<Deprecation>? deprecations,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxMeta() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.apiVersion,
          _that.boxVersion,
          _that.boxId,
          _that.name,
          _that.epoch,
          _that.headSeq,
          _that.capabilities,
          _that.minAppVersion,
          _that.sysop,
          _that.uiLanguage,
          _that.theme,
          _that.deprecations,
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      String apiVersion,
      String boxVersion,
      String boxId,
      String name,
      String epoch,
      @SeqConverter() Seq headSeq,
      Set<String> capabilities,
      String minAppVersion,
      @JsonKey(includeIfNull: false) MetaSysop? sysop,
      @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown) UiLanguage? uiLanguage,
      @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown) BoxTheme? theme,
      @JsonKey(includeIfNull: false) List<Deprecation>? deprecations,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxMeta():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.apiVersion,
          _that.boxVersion,
          _that.boxId,
          _that.name,
          _that.epoch,
          _that.headSeq,
          _that.capabilities,
          _that.minAppVersion,
          _that.sysop,
          _that.uiLanguage,
          _that.theme,
          _that.deprecations,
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
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      String apiVersion,
      String boxVersion,
      String boxId,
      String name,
      String epoch,
      @SeqConverter() Seq headSeq,
      Set<String> capabilities,
      String minAppVersion,
      @JsonKey(includeIfNull: false) MetaSysop? sysop,
      @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown) UiLanguage? uiLanguage,
      @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown) BoxTheme? theme,
      @JsonKey(includeIfNull: false) List<Deprecation>? deprecations,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxMeta() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.apiVersion,
          _that.boxVersion,
          _that.boxId,
          _that.name,
          _that.epoch,
          _that.headSeq,
          _that.capabilities,
          _that.minAppVersion,
          _that.sysop,
          _that.uiLanguage,
          _that.theme,
          _that.deprecations,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BoxMeta extends BoxMeta {
  const _BoxMeta({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.apiVersion,
    required this.boxVersion,
    required this.boxId,
    required this.name,
    required this.epoch,
    @SeqConverter() required this.headSeq,
    Set<String> capabilities = const <String>{},
    required this.minAppVersion,
    @JsonKey(includeIfNull: false) this.sysop,
    @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown) this.uiLanguage,
    @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown) this.theme,
    @JsonKey(includeIfNull: false) List<Deprecation>? deprecations,
  }) : _capabilities = capabilities,
       _deprecations = deprecations,
       super._();
  factory _BoxMeta.fromJson(Map<String, dynamic> json) => _$BoxMetaFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;

  /// `major.minor` of the API the box serves; the major is the path's.
  @override
  final String apiVersion;
  @override
  final String boxVersion;
  @override
  final String boxId;

  /// SWARMBOX_NAME: what the screens call the box.
  @override
  final String name;
  @override
  final String epoch;
  @override
  @SeqConverter()
  final Seq headSeq;

  /// Kept as text: a capability of a newer box is still a capability.
  final Set<String> _capabilities;

  /// Kept as text: a capability of a newer box is still a capability.
  @override
  @JsonKey()
  Set<String> get capabilities {
    if (_capabilities is EqualUnmodifiableSetView) return _capabilities;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(_capabilities);
  }

  @override
  final String minAppVersion;

  /// Absent when the box has no sysop.
  @override
  @JsonKey(includeIfNull: false)
  final MetaSysop? sysop;

  /// The Studio's language (1.9), the default of the app's System choice; absent from an older box.
  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown)
  final UiLanguage? uiLanguage;

  /// The Studio's and the cockpit's theme family (1.12), what "Same as the box" shows; absent from an older box.
  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown)
  final BoxTheme? theme;

  /// Absent when nothing is deprecated.
  final List<Deprecation>? _deprecations;

  /// Absent when nothing is deprecated.
  @override
  @JsonKey(includeIfNull: false)
  List<Deprecation>? get deprecations {
    final value = _deprecations;
    if (value == null) return null;
    if (_deprecations is EqualUnmodifiableListView) return _deprecations;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(value);
  }

  /// Create a copy of BoxMeta
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BoxMetaCopyWith<_BoxMeta> get copyWith => __$BoxMetaCopyWithImpl<_BoxMeta>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BoxMetaToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BoxMeta &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.apiVersion, apiVersion) || other.apiVersion == apiVersion) &&
            (identical(other.boxVersion, boxVersion) || other.boxVersion == boxVersion) &&
            (identical(other.boxId, boxId) || other.boxId == boxId) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.epoch, epoch) || other.epoch == epoch) &&
            (identical(other.headSeq, headSeq) || other.headSeq == headSeq) &&
            const DeepCollectionEquality().equals(other.capabilities, _capabilities) &&
            (identical(other.minAppVersion, minAppVersion) || other.minAppVersion == minAppVersion) &&
            (identical(other.sysop, sysop) || other.sysop == sysop) &&
            (identical(other.uiLanguage, uiLanguage) || other.uiLanguage == uiLanguage) &&
            (identical(other.theme, theme) || other.theme == theme) &&
            const DeepCollectionEquality().equals(other.deprecations, _deprecations));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      apiVersion,
      boxVersion,
      boxId,
      name,
      epoch,
      headSeq,
      const DeepCollectionEquality().hash(_capabilities),
      minAppVersion,
      sysop,
      uiLanguage,
      theme,
      const DeepCollectionEquality().hash(_deprecations),
    );
  }

  @override
  String toString() {
    return 'BoxMeta(serverTime: $serverTime, seq: $seq, apiVersion: $apiVersion, boxVersion: $boxVersion, boxId: $boxId, name: $name, epoch: $epoch, headSeq: $headSeq, capabilities: $capabilities, minAppVersion: $minAppVersion, sysop: $sysop, uiLanguage: $uiLanguage, theme: $theme, deprecations: $deprecations)';
  }
}

/// @nodoc
abstract mixin class _$BoxMetaCopyWith<$Res> implements $BoxMetaCopyWith<$Res> {
  factory _$BoxMetaCopyWith(_BoxMeta value, $Res Function(_BoxMeta) _then) = __$BoxMetaCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String apiVersion,
    String boxVersion,
    String boxId,
    String name,
    String epoch,
    @SeqConverter() Seq headSeq,
    Set<String> capabilities,
    String minAppVersion,
    @JsonKey(includeIfNull: false) MetaSysop? sysop,
    @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown) UiLanguage? uiLanguage,
    @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown) BoxTheme? theme,
    @JsonKey(includeIfNull: false) List<Deprecation>? deprecations,
  });

  @override
  $MetaSysopCopyWith<$Res>? get sysop;
}

/// @nodoc
class __$BoxMetaCopyWithImpl<$Res> implements _$BoxMetaCopyWith<$Res> {
  __$BoxMetaCopyWithImpl(this._self, this._then);

  final _BoxMeta _self;
  final $Res Function(_BoxMeta) _then;

  /// Create a copy of BoxMeta
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? apiVersion = null,
    Object? boxVersion = null,
    Object? boxId = null,
    Object? name = null,
    Object? epoch = null,
    Object? headSeq = null,
    Object? capabilities = null,
    Object? minAppVersion = null,
    Object? sysop = freezed,
    Object? uiLanguage = freezed,
    Object? theme = freezed,
    Object? deprecations = freezed,
  }) {
    return _then(
      _BoxMeta(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        apiVersion: null == apiVersion
            ? _self.apiVersion
            : apiVersion // ignore: cast_nullable_to_non_nullable
                  as String,
        boxVersion: null == boxVersion
            ? _self.boxVersion
            : boxVersion // ignore: cast_nullable_to_non_nullable
                  as String,
        boxId: null == boxId
            ? _self.boxId
            : boxId // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        epoch: null == epoch
            ? _self.epoch
            : epoch // ignore: cast_nullable_to_non_nullable
                  as String,
        headSeq: null == headSeq
            ? _self.headSeq
            : headSeq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        capabilities: null == capabilities
            ? _self._capabilities
            : capabilities // ignore: cast_nullable_to_non_nullable
                  as Set<String>,
        minAppVersion: null == minAppVersion
            ? _self.minAppVersion
            : minAppVersion // ignore: cast_nullable_to_non_nullable
                  as String,
        sysop: freezed == sysop
            ? _self.sysop
            : sysop // ignore: cast_nullable_to_non_nullable
                  as MetaSysop?,
        uiLanguage: freezed == uiLanguage
            ? _self.uiLanguage
            : uiLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage?,
        theme: freezed == theme
            ? _self.theme
            : theme // ignore: cast_nullable_to_non_nullable
                  as BoxTheme?,
        deprecations: freezed == deprecations
            ? _self._deprecations
            : deprecations // ignore: cast_nullable_to_non_nullable
                  as List<Deprecation>?,
      ),
    );
  }

  /// Create a copy of BoxMeta
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $MetaSysopCopyWith<$Res>? get sysop {
    if (_self.sysop == null) {
      return null;
    }

    return $MetaSysopCopyWith<$Res>(_self.sysop!, (value) {
      return _then(_self.copyWith(sysop: value));
    });
  }
}

/// @nodoc
mixin _$MetaSysop {
  @JsonKey(unknownEnumValue: Autonomy.unknown)
  Autonomy get autonomy;
  @JsonKey(includeIfNull: false)
  String? get brain;
  @JsonKey(includeIfNull: false)
  String? get model;
  @JsonKey(includeIfNull: false)
  int? get countdown;
  @JsonKey(includeIfNull: false)
  bool? get autoname;
  @JsonKey(includeIfNull: false)
  bool? get autocontext;
  @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown)
  SummariesMode? get summaries;
  @JsonKey(includeIfNull: false)
  List<String>? get brains;
  @JsonKey(includeIfNull: false)
  List<String>? get models;

  /// Create a copy of MetaSysop
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $MetaSysopCopyWith<MetaSysop> get copyWith => _$MetaSysopCopyWithImpl<MetaSysop>(this as MetaSysop, _$identity);

  /// Serializes this MetaSysop to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as MetaSysop;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is MetaSysop &&
            (identical(other.autonomy, _this.autonomy) || other.autonomy == _this.autonomy) &&
            (identical(other.brain, _this.brain) || other.brain == _this.brain) &&
            (identical(other.model, _this.model) || other.model == _this.model) &&
            (identical(other.countdown, _this.countdown) || other.countdown == _this.countdown) &&
            (identical(other.autoname, _this.autoname) || other.autoname == _this.autoname) &&
            (identical(other.autocontext, _this.autocontext) || other.autocontext == _this.autocontext) &&
            (identical(other.summaries, _this.summaries) || other.summaries == _this.summaries) &&
            const DeepCollectionEquality().equals(other.brains, _this.brains) &&
            const DeepCollectionEquality().equals(other.models, _this.models));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as MetaSysop;
    return Object.hash(
      runtimeType,
      _this.autonomy,
      _this.brain,
      _this.model,
      _this.countdown,
      _this.autoname,
      _this.autocontext,
      _this.summaries,
      const DeepCollectionEquality().hash(_this.brains),
      const DeepCollectionEquality().hash(_this.models),
    );
  }

  @override
  String toString() {
    final _this = this as MetaSysop;
    return 'MetaSysop(autonomy: ${_this.autonomy}, brain: ${_this.brain}, model: ${_this.model}, countdown: ${_this.countdown}, autoname: ${_this.autoname}, autocontext: ${_this.autocontext}, summaries: ${_this.summaries}, brains: ${_this.brains}, models: ${_this.models})';
  }
}

/// @nodoc
abstract mixin class $MetaSysopCopyWith<$Res> {
  factory $MetaSysopCopyWith(MetaSysop value, $Res Function(MetaSysop) _then) = _$MetaSysopCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
    @JsonKey(includeIfNull: false) String? brain,
    @JsonKey(includeIfNull: false) String? model,
    @JsonKey(includeIfNull: false) int? countdown,
    @JsonKey(includeIfNull: false) bool? autoname,
    @JsonKey(includeIfNull: false) bool? autocontext,
    @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
    @JsonKey(includeIfNull: false) List<String>? brains,
    @JsonKey(includeIfNull: false) List<String>? models,
  });
}

/// @nodoc
class _$MetaSysopCopyWithImpl<$Res> implements $MetaSysopCopyWith<$Res> {
  _$MetaSysopCopyWithImpl(this._self, this._then);

  final MetaSysop _self;
  final $Res Function(MetaSysop) _then;

  /// Create a copy of MetaSysop
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? autonomy = null,
    Object? brain = freezed,
    Object? model = freezed,
    Object? countdown = freezed,
    Object? autoname = freezed,
    Object? autocontext = freezed,
    Object? summaries = freezed,
    Object? brains = freezed,
    Object? models = freezed,
  }) {
    return _then(
      MetaSysop(
        autonomy: null == autonomy
            ? _self.autonomy
            : autonomy // ignore: cast_nullable_to_non_nullable
                  as Autonomy,
        brain: freezed == brain
            ? _self.brain
            : brain // ignore: cast_nullable_to_non_nullable
                  as String?,
        model: freezed == model
            ? _self.model
            : model // ignore: cast_nullable_to_non_nullable
                  as String?,
        countdown: freezed == countdown
            ? _self.countdown
            : countdown // ignore: cast_nullable_to_non_nullable
                  as int?,
        autoname: freezed == autoname
            ? _self.autoname
            : autoname // ignore: cast_nullable_to_non_nullable
                  as bool?,
        autocontext: freezed == autocontext
            ? _self.autocontext
            : autocontext // ignore: cast_nullable_to_non_nullable
                  as bool?,
        summaries: freezed == summaries
            ? _self.summaries
            : summaries // ignore: cast_nullable_to_non_nullable
                  as SummariesMode?,
        brains: freezed == brains
            ? _self.brains
            : brains // ignore: cast_nullable_to_non_nullable
                  as List<String>?,
        models: freezed == models
            ? _self.models
            : models // ignore: cast_nullable_to_non_nullable
                  as List<String>?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [MetaSysop].
extension MetaSysopPatterns on MetaSysop {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_MetaSysop value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _MetaSysop() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_MetaSysop value) $default) {
    final _that = this;
    switch (_that) {
      case _MetaSysop():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_MetaSysop value)? $default) {
    final _that = this;
    switch (_that) {
      case _MetaSysop() when $default != null:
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
      @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
      @JsonKey(includeIfNull: false) String? brain,
      @JsonKey(includeIfNull: false) String? model,
      @JsonKey(includeIfNull: false) int? countdown,
      @JsonKey(includeIfNull: false) bool? autoname,
      @JsonKey(includeIfNull: false) bool? autocontext,
      @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
      @JsonKey(includeIfNull: false) List<String>? brains,
      @JsonKey(includeIfNull: false) List<String>? models,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MetaSysop() when $default != null:
        return $default(
          _that.autonomy,
          _that.brain,
          _that.model,
          _that.countdown,
          _that.autoname,
          _that.autocontext,
          _that.summaries,
          _that.brains,
          _that.models,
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
      @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
      @JsonKey(includeIfNull: false) String? brain,
      @JsonKey(includeIfNull: false) String? model,
      @JsonKey(includeIfNull: false) int? countdown,
      @JsonKey(includeIfNull: false) bool? autoname,
      @JsonKey(includeIfNull: false) bool? autocontext,
      @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
      @JsonKey(includeIfNull: false) List<String>? brains,
      @JsonKey(includeIfNull: false) List<String>? models,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MetaSysop():
        return $default(
          _that.autonomy,
          _that.brain,
          _that.model,
          _that.countdown,
          _that.autoname,
          _that.autocontext,
          _that.summaries,
          _that.brains,
          _that.models,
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
      @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
      @JsonKey(includeIfNull: false) String? brain,
      @JsonKey(includeIfNull: false) String? model,
      @JsonKey(includeIfNull: false) int? countdown,
      @JsonKey(includeIfNull: false) bool? autoname,
      @JsonKey(includeIfNull: false) bool? autocontext,
      @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
      @JsonKey(includeIfNull: false) List<String>? brains,
      @JsonKey(includeIfNull: false) List<String>? models,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MetaSysop() when $default != null:
        return $default(
          _that.autonomy,
          _that.brain,
          _that.model,
          _that.countdown,
          _that.autoname,
          _that.autocontext,
          _that.summaries,
          _that.brains,
          _that.models,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _MetaSysop implements MetaSysop {
  const _MetaSysop({
    @JsonKey(unknownEnumValue: Autonomy.unknown) required this.autonomy,
    @JsonKey(includeIfNull: false) this.brain,
    @JsonKey(includeIfNull: false) this.model,
    @JsonKey(includeIfNull: false) this.countdown,
    @JsonKey(includeIfNull: false) this.autoname,
    @JsonKey(includeIfNull: false) this.autocontext,
    @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) this.summaries,
    @JsonKey(includeIfNull: false) List<String>? brains,
    @JsonKey(includeIfNull: false) List<String>? models,
  }) : _brains = brains,
       _models = models;
  factory _MetaSysop.fromJson(Map<String, dynamic> json) => _$MetaSysopFromJson(json);

  @override
  @JsonKey(unknownEnumValue: Autonomy.unknown)
  final Autonomy autonomy;
  @override
  @JsonKey(includeIfNull: false)
  final String? brain;
  @override
  @JsonKey(includeIfNull: false)
  final String? model;
  @override
  @JsonKey(includeIfNull: false)
  final int? countdown;
  @override
  @JsonKey(includeIfNull: false)
  final bool? autoname;
  @override
  @JsonKey(includeIfNull: false)
  final bool? autocontext;
  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown)
  final SummariesMode? summaries;
  final List<String>? _brains;
  @override
  @JsonKey(includeIfNull: false)
  List<String>? get brains {
    final value = _brains;
    if (value == null) return null;
    if (_brains is EqualUnmodifiableListView) return _brains;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(value);
  }

  final List<String>? _models;
  @override
  @JsonKey(includeIfNull: false)
  List<String>? get models {
    final value = _models;
    if (value == null) return null;
    if (_models is EqualUnmodifiableListView) return _models;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(value);
  }

  /// Create a copy of MetaSysop
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$MetaSysopCopyWith<_MetaSysop> get copyWith => __$MetaSysopCopyWithImpl<_MetaSysop>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$MetaSysopToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _MetaSysop &&
            (identical(other.autonomy, autonomy) || other.autonomy == autonomy) &&
            (identical(other.brain, brain) || other.brain == brain) &&
            (identical(other.model, model) || other.model == model) &&
            (identical(other.countdown, countdown) || other.countdown == countdown) &&
            (identical(other.autoname, autoname) || other.autoname == autoname) &&
            (identical(other.autocontext, autocontext) || other.autocontext == autocontext) &&
            (identical(other.summaries, summaries) || other.summaries == summaries) &&
            const DeepCollectionEquality().equals(other.brains, _brains) &&
            const DeepCollectionEquality().equals(other.models, _models));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      autonomy,
      brain,
      model,
      countdown,
      autoname,
      autocontext,
      summaries,
      const DeepCollectionEquality().hash(_brains),
      const DeepCollectionEquality().hash(_models),
    );
  }

  @override
  String toString() {
    return 'MetaSysop(autonomy: $autonomy, brain: $brain, model: $model, countdown: $countdown, autoname: $autoname, autocontext: $autocontext, summaries: $summaries, brains: $brains, models: $models)';
  }
}

/// @nodoc
abstract mixin class _$MetaSysopCopyWith<$Res> implements $MetaSysopCopyWith<$Res> {
  factory _$MetaSysopCopyWith(_MetaSysop value, $Res Function(_MetaSysop) _then) = __$MetaSysopCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: Autonomy.unknown) Autonomy autonomy,
    @JsonKey(includeIfNull: false) String? brain,
    @JsonKey(includeIfNull: false) String? model,
    @JsonKey(includeIfNull: false) int? countdown,
    @JsonKey(includeIfNull: false) bool? autoname,
    @JsonKey(includeIfNull: false) bool? autocontext,
    @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
    @JsonKey(includeIfNull: false) List<String>? brains,
    @JsonKey(includeIfNull: false) List<String>? models,
  });
}

/// @nodoc
class __$MetaSysopCopyWithImpl<$Res> implements _$MetaSysopCopyWith<$Res> {
  __$MetaSysopCopyWithImpl(this._self, this._then);

  final _MetaSysop _self;
  final $Res Function(_MetaSysop) _then;

  /// Create a copy of MetaSysop
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? autonomy = null,
    Object? brain = freezed,
    Object? model = freezed,
    Object? countdown = freezed,
    Object? autoname = freezed,
    Object? autocontext = freezed,
    Object? summaries = freezed,
    Object? brains = freezed,
    Object? models = freezed,
  }) {
    return _then(
      _MetaSysop(
        autonomy: null == autonomy
            ? _self.autonomy
            : autonomy // ignore: cast_nullable_to_non_nullable
                  as Autonomy,
        brain: freezed == brain
            ? _self.brain
            : brain // ignore: cast_nullable_to_non_nullable
                  as String?,
        model: freezed == model
            ? _self.model
            : model // ignore: cast_nullable_to_non_nullable
                  as String?,
        countdown: freezed == countdown
            ? _self.countdown
            : countdown // ignore: cast_nullable_to_non_nullable
                  as int?,
        autoname: freezed == autoname
            ? _self.autoname
            : autoname // ignore: cast_nullable_to_non_nullable
                  as bool?,
        autocontext: freezed == autocontext
            ? _self.autocontext
            : autocontext // ignore: cast_nullable_to_non_nullable
                  as bool?,
        summaries: freezed == summaries
            ? _self.summaries
            : summaries // ignore: cast_nullable_to_non_nullable
                  as SummariesMode?,
        brains: freezed == brains
            ? _self._brains
            : brains // ignore: cast_nullable_to_non_nullable
                  as List<String>?,
        models: freezed == models
            ? _self._models
            : models // ignore: cast_nullable_to_non_nullable
                  as List<String>?,
      ),
    );
  }
}

/// @nodoc
mixin _$Deprecation {
  String get field;
  String get since;
  @JsonKey(includeIfNull: false)
  String? get note;

  /// Create a copy of Deprecation
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $DeprecationCopyWith<Deprecation> get copyWith =>
      _$DeprecationCopyWithImpl<Deprecation>(this as Deprecation, _$identity);

  /// Serializes this Deprecation to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Deprecation;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Deprecation &&
            (identical(other.field, _this.field) || other.field == _this.field) &&
            (identical(other.since, _this.since) || other.since == _this.since) &&
            (identical(other.note, _this.note) || other.note == _this.note));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Deprecation;
    return Object.hash(runtimeType, _this.field, _this.since, _this.note);
  }

  @override
  String toString() {
    final _this = this as Deprecation;
    return 'Deprecation(field: ${_this.field}, since: ${_this.since}, note: ${_this.note})';
  }
}

/// @nodoc
abstract mixin class $DeprecationCopyWith<$Res> {
  factory $DeprecationCopyWith(Deprecation value, $Res Function(Deprecation) _then) = _$DeprecationCopyWithImpl;
  @useResult
  $Res call({String field, String since, @JsonKey(includeIfNull: false) String? note});
}

/// @nodoc
class _$DeprecationCopyWithImpl<$Res> implements $DeprecationCopyWith<$Res> {
  _$DeprecationCopyWithImpl(this._self, this._then);

  final Deprecation _self;
  final $Res Function(Deprecation) _then;

  /// Create a copy of Deprecation
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? field = null, Object? since = null, Object? note = freezed}) {
    return _then(
      Deprecation(
        field: null == field
            ? _self.field
            : field // ignore: cast_nullable_to_non_nullable
                  as String,
        since: null == since
            ? _self.since
            : since // ignore: cast_nullable_to_non_nullable
                  as String,
        note: freezed == note
            ? _self.note
            : note // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Deprecation].
extension DeprecationPatterns on Deprecation {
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
    TResult Function(_Deprecation value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Deprecation() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Deprecation value) $default) {
    final _that = this;
    switch (_that) {
      case _Deprecation():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Deprecation value)? $default) {
    final _that = this;
    switch (_that) {
      case _Deprecation() when $default != null:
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
    TResult Function(String field, String since, @JsonKey(includeIfNull: false) String? note)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Deprecation() when $default != null:
        return $default(_that.field, _that.since, _that.note);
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
    TResult Function(String field, String since, @JsonKey(includeIfNull: false) String? note) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Deprecation():
        return $default(_that.field, _that.since, _that.note);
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
    TResult? Function(String field, String since, @JsonKey(includeIfNull: false) String? note)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Deprecation() when $default != null:
        return $default(_that.field, _that.since, _that.note);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Deprecation implements Deprecation {
  const _Deprecation({required this.field, required this.since, @JsonKey(includeIfNull: false) this.note});
  factory _Deprecation.fromJson(Map<String, dynamic> json) => _$DeprecationFromJson(json);

  @override
  final String field;
  @override
  final String since;
  @override
  @JsonKey(includeIfNull: false)
  final String? note;

  /// Create a copy of Deprecation
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$DeprecationCopyWith<_Deprecation> get copyWith => __$DeprecationCopyWithImpl<_Deprecation>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$DeprecationToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Deprecation &&
            (identical(other.field, field) || other.field == field) &&
            (identical(other.since, since) || other.since == since) &&
            (identical(other.note, note) || other.note == note));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, field, since, note);
  }

  @override
  String toString() {
    return 'Deprecation(field: $field, since: $since, note: $note)';
  }
}

/// @nodoc
abstract mixin class _$DeprecationCopyWith<$Res> implements $DeprecationCopyWith<$Res> {
  factory _$DeprecationCopyWith(_Deprecation value, $Res Function(_Deprecation) _then) = __$DeprecationCopyWithImpl;
  @override
  @useResult
  $Res call({String field, String since, @JsonKey(includeIfNull: false) String? note});
}

/// @nodoc
class __$DeprecationCopyWithImpl<$Res> implements _$DeprecationCopyWith<$Res> {
  __$DeprecationCopyWithImpl(this._self, this._then);

  final _Deprecation _self;
  final $Res Function(_Deprecation) _then;

  /// Create a copy of Deprecation
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? field = null, Object? since = null, Object? note = freezed}) {
    return _then(
      _Deprecation(
        field: null == field
            ? _self.field
            : field // ignore: cast_nullable_to_non_nullable
                  as String,
        since: null == since
            ? _self.since
            : since // ignore: cast_nullable_to_non_nullable
                  as String,
        note: freezed == note
            ? _self.note
            : note // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}
