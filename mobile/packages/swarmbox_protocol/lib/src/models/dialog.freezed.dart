// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'dialog.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$DialogDescriptor {
  String get dialogId;
  @JsonKey(unknownEnumValue: DialogKind.unknown)
  DialogKind get kind;
  String get title;
  String? get detail;
  @JsonKey(unknownEnumValue: Risk.unknown)
  Risk get risk;
  List<DialogOption> get options;
  @JsonKey(unknownEnumValue: DialogFallback.unknown)
  DialogFallback? get fallback;

  /// Create a copy of DialogDescriptor
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $DialogDescriptorCopyWith<DialogDescriptor> get copyWith =>
      _$DialogDescriptorCopyWithImpl<DialogDescriptor>(this as DialogDescriptor, _$identity);

  /// Serializes this DialogDescriptor to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as DialogDescriptor;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is DialogDescriptor &&
            (identical(other.dialogId, _this.dialogId) || other.dialogId == _this.dialogId) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.title, _this.title) || other.title == _this.title) &&
            (identical(other.detail, _this.detail) || other.detail == _this.detail) &&
            (identical(other.risk, _this.risk) || other.risk == _this.risk) &&
            const DeepCollectionEquality().equals(other.options, _this.options) &&
            (identical(other.fallback, _this.fallback) || other.fallback == _this.fallback));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as DialogDescriptor;
    return Object.hash(
      runtimeType,
      _this.dialogId,
      _this.kind,
      _this.title,
      _this.detail,
      _this.risk,
      const DeepCollectionEquality().hash(_this.options),
      _this.fallback,
    );
  }

  @override
  String toString() {
    final _this = this as DialogDescriptor;
    return 'DialogDescriptor(dialogId: ${_this.dialogId}, kind: ${_this.kind}, title: ${_this.title}, detail: ${_this.detail}, risk: ${_this.risk}, options: ${_this.options}, fallback: ${_this.fallback})';
  }
}

/// @nodoc
abstract mixin class $DialogDescriptorCopyWith<$Res> {
  factory $DialogDescriptorCopyWith(DialogDescriptor value, $Res Function(DialogDescriptor) _then) =
      _$DialogDescriptorCopyWithImpl;
  @useResult
  $Res call({
    String dialogId,
    @JsonKey(unknownEnumValue: DialogKind.unknown) DialogKind kind,
    String title,
    String? detail,
    @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
    List<DialogOption> options,
    @JsonKey(unknownEnumValue: DialogFallback.unknown) DialogFallback? fallback,
  });
}

/// @nodoc
class _$DialogDescriptorCopyWithImpl<$Res> implements $DialogDescriptorCopyWith<$Res> {
  _$DialogDescriptorCopyWithImpl(this._self, this._then);

  final DialogDescriptor _self;
  final $Res Function(DialogDescriptor) _then;

  /// Create a copy of DialogDescriptor
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? dialogId = null,
    Object? kind = null,
    Object? title = null,
    Object? detail = freezed,
    Object? risk = null,
    Object? options = null,
    Object? fallback = freezed,
  }) {
    return _then(
      DialogDescriptor(
        dialogId: null == dialogId
            ? _self.dialogId
            : dialogId // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as DialogKind,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        detail: freezed == detail
            ? _self.detail
            : detail // ignore: cast_nullable_to_non_nullable
                  as String?,
        risk: null == risk
            ? _self.risk
            : risk // ignore: cast_nullable_to_non_nullable
                  as Risk,
        options: null == options
            ? _self.options
            : options // ignore: cast_nullable_to_non_nullable
                  as List<DialogOption>,
        fallback: freezed == fallback
            ? _self.fallback
            : fallback // ignore: cast_nullable_to_non_nullable
                  as DialogFallback?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [DialogDescriptor].
extension DialogDescriptorPatterns on DialogDescriptor {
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
    TResult Function(_DialogDescriptor value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _DialogDescriptor() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_DialogDescriptor value) $default) {
    final _that = this;
    switch (_that) {
      case _DialogDescriptor():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_DialogDescriptor value)? $default) {
    final _that = this;
    switch (_that) {
      case _DialogDescriptor() when $default != null:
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
      String dialogId,
      @JsonKey(unknownEnumValue: DialogKind.unknown) DialogKind kind,
      String title,
      String? detail,
      @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
      List<DialogOption> options,
      @JsonKey(unknownEnumValue: DialogFallback.unknown) DialogFallback? fallback,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _DialogDescriptor() when $default != null:
        return $default(
          _that.dialogId,
          _that.kind,
          _that.title,
          _that.detail,
          _that.risk,
          _that.options,
          _that.fallback,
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
      String dialogId,
      @JsonKey(unknownEnumValue: DialogKind.unknown) DialogKind kind,
      String title,
      String? detail,
      @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
      List<DialogOption> options,
      @JsonKey(unknownEnumValue: DialogFallback.unknown) DialogFallback? fallback,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _DialogDescriptor():
        return $default(
          _that.dialogId,
          _that.kind,
          _that.title,
          _that.detail,
          _that.risk,
          _that.options,
          _that.fallback,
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
      String dialogId,
      @JsonKey(unknownEnumValue: DialogKind.unknown) DialogKind kind,
      String title,
      String? detail,
      @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
      List<DialogOption> options,
      @JsonKey(unknownEnumValue: DialogFallback.unknown) DialogFallback? fallback,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _DialogDescriptor() when $default != null:
        return $default(
          _that.dialogId,
          _that.kind,
          _that.title,
          _that.detail,
          _that.risk,
          _that.options,
          _that.fallback,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _DialogDescriptor implements DialogDescriptor {
  const _DialogDescriptor({
    required this.dialogId,
    @JsonKey(unknownEnumValue: DialogKind.unknown) required this.kind,
    required this.title,
    this.detail,
    @JsonKey(unknownEnumValue: Risk.unknown) required this.risk,
    required List<DialogOption> options,
    @JsonKey(unknownEnumValue: DialogFallback.unknown) this.fallback,
  }) : _options = options;
  factory _DialogDescriptor.fromJson(Map<String, dynamic> json) => _$DialogDescriptorFromJson(json);

  @override
  final String dialogId;
  @override
  @JsonKey(unknownEnumValue: DialogKind.unknown)
  final DialogKind kind;
  @override
  final String title;
  @override
  final String? detail;
  @override
  @JsonKey(unknownEnumValue: Risk.unknown)
  final Risk risk;
  final List<DialogOption> _options;
  @override
  List<DialogOption> get options {
    if (_options is EqualUnmodifiableListView) return _options;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_options);
  }

  @override
  @JsonKey(unknownEnumValue: DialogFallback.unknown)
  final DialogFallback? fallback;

  /// Create a copy of DialogDescriptor
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$DialogDescriptorCopyWith<_DialogDescriptor> get copyWith =>
      __$DialogDescriptorCopyWithImpl<_DialogDescriptor>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$DialogDescriptorToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _DialogDescriptor &&
            (identical(other.dialogId, dialogId) || other.dialogId == dialogId) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.detail, detail) || other.detail == detail) &&
            (identical(other.risk, risk) || other.risk == risk) &&
            const DeepCollectionEquality().equals(other.options, _options) &&
            (identical(other.fallback, fallback) || other.fallback == fallback));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      dialogId,
      kind,
      title,
      detail,
      risk,
      const DeepCollectionEquality().hash(_options),
      fallback,
    );
  }

  @override
  String toString() {
    return 'DialogDescriptor(dialogId: $dialogId, kind: $kind, title: $title, detail: $detail, risk: $risk, options: $options, fallback: $fallback)';
  }
}

/// @nodoc
abstract mixin class _$DialogDescriptorCopyWith<$Res> implements $DialogDescriptorCopyWith<$Res> {
  factory _$DialogDescriptorCopyWith(_DialogDescriptor value, $Res Function(_DialogDescriptor) _then) =
      __$DialogDescriptorCopyWithImpl;
  @override
  @useResult
  $Res call({
    String dialogId,
    @JsonKey(unknownEnumValue: DialogKind.unknown) DialogKind kind,
    String title,
    String? detail,
    @JsonKey(unknownEnumValue: Risk.unknown) Risk risk,
    List<DialogOption> options,
    @JsonKey(unknownEnumValue: DialogFallback.unknown) DialogFallback? fallback,
  });
}

/// @nodoc
class __$DialogDescriptorCopyWithImpl<$Res> implements _$DialogDescriptorCopyWith<$Res> {
  __$DialogDescriptorCopyWithImpl(this._self, this._then);

  final _DialogDescriptor _self;
  final $Res Function(_DialogDescriptor) _then;

  /// Create a copy of DialogDescriptor
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? dialogId = null,
    Object? kind = null,
    Object? title = null,
    Object? detail = freezed,
    Object? risk = null,
    Object? options = null,
    Object? fallback = freezed,
  }) {
    return _then(
      _DialogDescriptor(
        dialogId: null == dialogId
            ? _self.dialogId
            : dialogId // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as DialogKind,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        detail: freezed == detail
            ? _self.detail
            : detail // ignore: cast_nullable_to_non_nullable
                  as String?,
        risk: null == risk
            ? _self.risk
            : risk // ignore: cast_nullable_to_non_nullable
                  as Risk,
        options: null == options
            ? _self._options
            : options // ignore: cast_nullable_to_non_nullable
                  as List<DialogOption>,
        fallback: freezed == fallback
            ? _self.fallback
            : fallback // ignore: cast_nullable_to_non_nullable
                  as DialogFallback?,
      ),
    );
  }
}

/// @nodoc
mixin _$DialogOption {
  String get id;
  String get label;
  @JsonKey(unknownEnumValue: DialogOptionStyle.unknown)
  DialogOptionStyle get style;

  /// Create a copy of DialogOption
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $DialogOptionCopyWith<DialogOption> get copyWith =>
      _$DialogOptionCopyWithImpl<DialogOption>(this as DialogOption, _$identity);

  /// Serializes this DialogOption to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as DialogOption;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is DialogOption &&
            (identical(other.id, _this.id) || other.id == _this.id) &&
            (identical(other.label, _this.label) || other.label == _this.label) &&
            (identical(other.style, _this.style) || other.style == _this.style));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as DialogOption;
    return Object.hash(runtimeType, _this.id, _this.label, _this.style);
  }

  @override
  String toString() {
    final _this = this as DialogOption;
    return 'DialogOption(id: ${_this.id}, label: ${_this.label}, style: ${_this.style})';
  }
}

/// @nodoc
abstract mixin class $DialogOptionCopyWith<$Res> {
  factory $DialogOptionCopyWith(DialogOption value, $Res Function(DialogOption) _then) = _$DialogOptionCopyWithImpl;
  @useResult
  $Res call({String id, String label, @JsonKey(unknownEnumValue: DialogOptionStyle.unknown) DialogOptionStyle style});
}

/// @nodoc
class _$DialogOptionCopyWithImpl<$Res> implements $DialogOptionCopyWith<$Res> {
  _$DialogOptionCopyWithImpl(this._self, this._then);

  final DialogOption _self;
  final $Res Function(DialogOption) _then;

  /// Create a copy of DialogOption
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? id = null, Object? label = null, Object? style = null}) {
    return _then(
      DialogOption(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        label: null == label
            ? _self.label
            : label // ignore: cast_nullable_to_non_nullable
                  as String,
        style: null == style
            ? _self.style
            : style // ignore: cast_nullable_to_non_nullable
                  as DialogOptionStyle,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [DialogOption].
extension DialogOptionPatterns on DialogOption {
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
    TResult Function(_DialogOption value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _DialogOption() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_DialogOption value) $default) {
    final _that = this;
    switch (_that) {
      case _DialogOption():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_DialogOption value)? $default) {
    final _that = this;
    switch (_that) {
      case _DialogOption() when $default != null:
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
      String id,
      String label,
      @JsonKey(unknownEnumValue: DialogOptionStyle.unknown) DialogOptionStyle style,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _DialogOption() when $default != null:
        return $default(_that.id, _that.label, _that.style);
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
      String id,
      String label,
      @JsonKey(unknownEnumValue: DialogOptionStyle.unknown) DialogOptionStyle style,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _DialogOption():
        return $default(_that.id, _that.label, _that.style);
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
      String id,
      String label,
      @JsonKey(unknownEnumValue: DialogOptionStyle.unknown) DialogOptionStyle style,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _DialogOption() when $default != null:
        return $default(_that.id, _that.label, _that.style);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _DialogOption implements DialogOption {
  const _DialogOption({
    required this.id,
    required this.label,
    @JsonKey(unknownEnumValue: DialogOptionStyle.unknown) required this.style,
  });
  factory _DialogOption.fromJson(Map<String, dynamic> json) => _$DialogOptionFromJson(json);

  @override
  final String id;
  @override
  final String label;
  @override
  @JsonKey(unknownEnumValue: DialogOptionStyle.unknown)
  final DialogOptionStyle style;

  /// Create a copy of DialogOption
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$DialogOptionCopyWith<_DialogOption> get copyWith => __$DialogOptionCopyWithImpl<_DialogOption>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$DialogOptionToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _DialogOption &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.label, label) || other.label == label) &&
            (identical(other.style, style) || other.style == style));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, id, label, style);
  }

  @override
  String toString() {
    return 'DialogOption(id: $id, label: $label, style: $style)';
  }
}

/// @nodoc
abstract mixin class _$DialogOptionCopyWith<$Res> implements $DialogOptionCopyWith<$Res> {
  factory _$DialogOptionCopyWith(_DialogOption value, $Res Function(_DialogOption) _then) = __$DialogOptionCopyWithImpl;
  @override
  @useResult
  $Res call({String id, String label, @JsonKey(unknownEnumValue: DialogOptionStyle.unknown) DialogOptionStyle style});
}

/// @nodoc
class __$DialogOptionCopyWithImpl<$Res> implements _$DialogOptionCopyWith<$Res> {
  __$DialogOptionCopyWithImpl(this._self, this._then);

  final _DialogOption _self;
  final $Res Function(_DialogOption) _then;

  /// Create a copy of DialogOption
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? id = null, Object? label = null, Object? style = null}) {
    return _then(
      _DialogOption(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        label: null == label
            ? _self.label
            : label // ignore: cast_nullable_to_non_nullable
                  as String,
        style: null == style
            ? _self.style
            : style // ignore: cast_nullable_to_non_nullable
                  as DialogOptionStyle,
      ),
    );
  }
}
